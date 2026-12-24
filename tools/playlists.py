#!/usr/bin/env python3
"""List the playlists of a Blu-ray or 4K UHD backup (BDMV/PLAYLIST/*.mpls).

Shows for every playlist its running time, the size of its clips, tracks and chapters, and
marks the ones that are not what they seem:

  loop      a short clip repeated many times, longer than the film (obfuscation)
  play-all  strings together clips that are also playlists of their own (all episodes, all extras)
  copy      same content as a playlist with a lower number

    playlists.py archive/the-matrix/backup              table, largest first
    playlists.py archive/show-s01-d1/backup --episodes 4   which playlists are the 4 episodes
    playlists.py <folder> --playlist 800                clips, tracks and chapters of one playlist
    playlists.py <folder> --json                        everything, for scripts

<folder> is the backup folder (the one that contains BDMV) or a mounted disc or image.
--episodes applies the rule the Cinevia server uses to split a series disc (docs/series.md).
"""
import argparse
import json
import os
import struct
import sys

TICKS = 45000  # MPLS times count in 1/45000 s
CODECS = {0x01: "MPEG-1", 0x02: "MPEG-2", 0x1B: "H.264", 0x20: "H.264 MVC", 0x24: "HEVC", 0xEA: "VC-1",
          0x80: "LPCM", 0x81: "Dolby Digital", 0x82: "DTS", 0x83: "Dolby TrueHD", 0x84: "Dolby Digital Plus",
          0x85: "DTS-HD HR", 0x86: "DTS-HD MA", 0xA1: "Dolby Digital Plus", 0xA2: "DTS-HD", 0x90: "PGS", 0x92: "Text"}


def u8(b, p): return b[p]
def u16(b, p): return struct.unpack(">H", b[p:p + 2])[0]
def u32(b, p): return struct.unpack(">I", b[p:p + 4])[0]


def stream_table(b, s):
    """STN table of a PlayItem: video, audio and subtitle (PG) streams with PID and language."""
    count = {"video": u8(b, s + 4), "audio": u8(b, s + 5), "subtitles": u8(b, s + 6)}
    p = s + 16
    out = {"video": [], "audio": [], "subtitles": []}
    for kind in ("video", "audio", "subtitles"):
        for _ in range(count[kind]):
            entry_len, entry_type = u8(b, p), u8(b, p + 1)
            pid = u16(b, p + 2) if entry_type == 1 else u16(b, p + 4) if entry_type in (2, 4) else u16(b, p + 3)
            p += 1 + entry_len
            attr_len, coding = u8(b, p), u8(b, p + 1)
            language = ""
            if kind == "audio":
                language = b[p + 3:p + 6].decode("ascii", "replace")
            elif kind == "subtitles":
                language = b[p + 2:p + 5].decode("ascii", "replace")
            p += 1 + attr_len
            out[kind].append({"pid": pid, "language": language.strip("\x00 "), "codec": CODECS.get(coding, f"0x{coding:02x}")})
    return out


def read_playlist(path):
    with open(path, "rb") as f:
        b = f.read()
    if b[:4] != b"MPLS":
        raise ValueError("not an MPLS file")
    playlist, marks = u32(b, 8), u32(b, 12)
    p = playlist + 10
    items, streams = [], {"video": [], "audio": [], "subtitles": []}
    for i in range(u16(b, playlist + 6)):
        length = u16(b, p)
        q = p + 2
        flags = u16(b, q + 9)
        items.append({"clip": b[q:q + 5].decode("ascii", "replace"), "in": u32(b, q + 12), "out": u32(b, q + 16),
                      "connection": flags & 0x0F})
        if i == 0:
            s = q + 32
            if (flags >> 4) & 1:  # multi-angle: skip the angle list
                s += 2 + (u8(b, s) - 1) * 10
            streams = stream_table(b, s)
        p += 2 + length
    starts, total = [], 0
    for it in items:
        starts.append(total)
        total += it["out"] - it["in"]
    chapters = set()
    for k in range(u16(b, marks + 4)):
        m = marks + 6 + 14 * k
        if u8(b, m + 1) != 1:  # entry marks only
            continue
        ref, stamp = u16(b, m + 2), u32(b, m + 4)
        if ref < len(items):
            chapters.add(round((starts[ref] + stamp - items[ref]["in"]) / TICKS, 3))
    return {"duration": total / TICKS, "items": items, "streams": streams, "chapters": sorted(chapters)}


def unique_duration(items):
    """Running time without repetition: per clip the union of the ranges [in, out)."""
    ranges = {}
    for it in items:
        ranges.setdefault(it["clip"], []).append((it["in"], it["out"]))
    total = 0
    for spans in ranges.values():
        end = None
        for a, o in sorted(spans):
            if end is None or a > end:
                total += o - a
                end = o
            elif o > end:
                total += o - end
                end = o
    return total / TICKS


def load(folder):
    root = folder
    if os.path.isdir(os.path.join(folder, "BDMV")):
        root = os.path.join(folder, "BDMV")
    plist, stream = os.path.join(root, "PLAYLIST"), os.path.join(root, "STREAM")
    if not os.path.isdir(plist):
        sys.exit(f"{folder}: no BDMV/PLAYLIST folder here")

    def clip_size(clip):
        f = os.path.join(stream, clip + ".m2ts")
        return os.path.getsize(f) if os.path.exists(f) else 0

    all_ = {}
    for name in sorted(os.listdir(plist)):
        if not name.lower().endswith(".mpls"):
            continue
        try:
            x = read_playlist(os.path.join(plist, name))
        except (ValueError, IndexError, struct.error) as e:
            print(f"{name}: unreadable ({e})", file=sys.stderr)
            continue
        x["name"] = name[:-5]
        x["bytes"] = sum(clip_size(c) for c in {i["clip"] for i in x["items"]})
        x["unique"] = unique_duration(x["items"])
        x["content"] = ",".join(f"{i['clip']}@{i['in']}-{i['out']}" for i in x["items"])
        x["flags"] = []
        all_[x["name"]] = x
    # Flags
    single = {x["items"][0]["clip"] for x in all_.values() if len(x["items"]) == 1}
    seen = {}
    for name in sorted(all_):
        x = all_[name]
        if x["duration"] > 0 and x["unique"] < x["duration"] * 0.9:
            x["flags"].append("loop")
        clips = [i["clip"] for i in x["items"]]
        seamless = any(i["connection"] in (5, 6) for i in x["items"][1:])
        if len(clips) >= 3 and len(set(clips)) == len(clips) and all(c in single for c in clips) and not seamless:
            x["flags"].append("play-all")
        if x["content"] in seen:
            x["flags"].append(f"copy of {seen[x['content']]}")
        else:
            seen[x["content"]] = name
    return all_


def rank(x):
    """Largest first: data covered, then fewer clips, then more tracks, then the lower number."""
    tracks = sum(len(v) for v in x["streams"].values())
    return ("loop" not in x["flags"], x["bytes"], -len(x["items"]), tracks, -int(x["name"]) if x["name"].isdigit() else 0)


def hms(seconds):
    s = int(round(seconds))
    return f"{s // 3600}:{s // 60 % 60:02d}:{s % 60:02d}"


def episodes(all_, count):
    """Which playlists are the episodes: the rule of the Cinevia server (Match.episodesMatch).

    Pieces of 15 to 90 minutes, without copies; if there are still too many, drop one after another:
    the piece that is the sum of the others ("play all"), collections of short parts, further playlists
    on the same main clip, pieces under 60 % of the median, and finally keep a block of consecutively
    numbered playlists. Disc order (by number) is episode order.
    """
    c = [x for _, x in sorted(all_.items()) if 15 * 60 <= x["duration"] <= 90 * 60]
    seen, kept = set(), []
    for x in c:
        if x["content"] not in seen:
            seen.add(x["content"])
            kept.append(x)
    c = kept
    total = sum(x["duration"] for x in c)
    if len(c) > count:
        c = [x for x in c if not abs(x["duration"] * 2 - total) < 60]

    def parts(x):
        return [(i["clip"], (i["out"] - i["in"]) / TICKS) for i in x["items"]]
    if len(c) > count:
        c = [x for x in c if not max(d for _, d in parts(x)) < x["duration"] / 2]
    if len(c) > count:
        clips, kept = set(), []
        for x in c:
            main = max(parts(x), key=lambda t: t[1])[0]
            if main not in clips:
                clips.add(main)
                kept.append(x)
        c = kept
    if len(c) > count:
        median = sorted(x["duration"] for x in c)[len(c) // 2]
        c = [x for x in c if not x["duration"] < median * 0.6]
    if len(c) > count:
        numbers = [int(x["name"]) if x["name"].isdigit() else None for x in c]
        best = None
        for i in range(len(c) - count + 1):
            n = numbers[i]
            if n is None or not all(numbers[i + k] == n + k for k in range(1, count)):
                continue
            d = sum(x["duration"] for x in c[i:i + count])
            if best is None or d > best[1]:
                best = (i, d)
        if best:
            c = c[best[0]:best[0] + count]
    return c


def table(rows):
    print("playlist  time     unique   size      clips  video audio subs  chapters  notes")
    for x in rows:
        s = x["streams"]
        print(f"{x['name']:8s}  {hms(x['duration']):>7s}  {hms(x['unique']):>7s}  {x['bytes'] / 1e9:6.2f} GB  {len(x['items']):5d}  "
              f"{len(s['video']):5d} {len(s['audio']):5d} {len(s['subtitles']):4d}  {len(x['chapters']):8d}  {', '.join(x['flags'])}")


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("folder", help="backup folder that contains BDMV, or a mounted disc or image")
    p.add_argument("--all", action="store_true", help="list every playlist (default: the 15 largest)")
    p.add_argument("--playlist", metavar="N", help="show one playlist in detail (number, for example 800)")
    p.add_argument("--episodes", type=int, metavar="COUNT", help="find the playlists of COUNT episodes as Cinevia does")
    p.add_argument("--json", action="store_true", help="print JSON instead of a table")
    a = p.parse_args()
    all_ = load(a.folder)
    if not all_:
        sys.exit(f"{a.folder}: no readable playlists")
    ordered = sorted(all_.values(), key=rank, reverse=True)

    if a.playlist is not None:
        key = a.playlist.zfill(5)
        if key not in all_:
            sys.exit(f"playlist {a.playlist} not found")
        x = all_[key]
        if a.json:
            print(json.dumps(x, indent=1))
            return
        table([x])
        # A clip that is also a playlist of its own: in a play-all list this gives the order of the episodes.
        own = {}
        for name in sorted(all_):
            y = all_[name]
            if len(y["items"]) == 1 and name != key:
                own.setdefault(y["items"][0]["clip"], name)
        print("\nclips, in playing order:")
        for i in x["items"]:
            also = f"  = playlist {own[i['clip']]}" if i["clip"] in own else ""
            print(f"  {i['clip']}.m2ts  {hms((i['out'] - i['in']) / TICKS)}{also}")
        for kind in ("video", "audio", "subtitles"):
            for t in x["streams"][kind]:
                print(f"{kind:9s} PID 0x{t['pid']:04x}  {t['language'] or '   '}  {t['codec']}")
        print("chapters: " + (", ".join(hms(c) for c in x["chapters"]) or "none"))
        return

    if a.episodes is not None:
        if a.episodes < 2:
            sys.exit("--episodes needs a count of 2 or more")
        found = episodes(all_, a.episodes)
        ok = len(found) == a.episodes
        if a.json:
            print(json.dumps({"match": ok, "episodes": [{"episode": n + 1, "playlist": x["name"], "duration": x["duration"]}
                                                        for n, x in enumerate(found)] if ok else [],
                              "candidates": [x["name"] for x in found]}, indent=1))
        elif ok:
            print(f"{a.episodes} episodes, in disc order:")
            for n, x in enumerate(found, 1):
                print(f"  episode {n}: playlist {x['name']}  {hms(x['duration'])}  {x['bytes'] / 1e9:.2f} GB")
            print("Disc order is not always broadcast order: compare running times with an episode guide (docs/series.md).")
        else:
            print(f"No clear match: {len(found)} candidate playlists for {a.episodes} episodes "
                  f"({', '.join(x['name'] for x in found) or 'none'}).")
            print("Cinevia will keep this disc as one title. Check the table (--all) and docs/series.md.")
        sys.exit(0 if ok else 1)

    if a.json:
        print(json.dumps({"main": ordered[0]["name"], "playlists": ordered}, indent=1))
        return
    rows = ordered if a.all else ordered[:15]
    table(rows)
    if len(rows) < len(ordered):
        print(f"... and {len(ordered) - len(rows)} more (--all)")
    print(f"\nLargest playlist without repetition: {ordered[0]['name']} ({hms(ordered[0]['duration'])})")
    same = [x["name"] for x in ordered[1:] if abs(x["duration"] - ordered[0]["duration"]) < 2 and "loop" not in x["flags"]
            and not any(f.startswith("copy") for f in x["flags"])]
    if same:
        print(f"Same length: {', '.join(same)}. Such playlists often differ only in the language of the first clip "
              "(titles, opening crawl); look at them before you choose (docs/blu-ray.md).")


if __name__ == "__main__":
    main()
