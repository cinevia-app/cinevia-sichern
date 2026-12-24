#!/usr/bin/env python3
"""List the title sets of a DVD backup and point out decoys.

Players and catalogs usually take the longest title for the film. Some DVDs carry title sets
that claim a long running time but hold little data, so that the longest one is not the film.
This tool reads the IFO files (nothing is decoded) and compares running time with size:

  DECOY       the longest title set is not the one with the most data
  SUSPICIOUS  the longest title set has under 2.5 Mbit/s for more than 30 minutes
  SAME LENGTH other title sets run exactly as long (language versions, angles, copies)
  ok          the longest title set is also the largest

    dvd-titles.py archive/memento/backup          a backup folder (contains VIDEO_TS)
    dvd-titles.py archive/memento/memento.img     a DVD image, read directly (ISO 9660)
    dvd-titles.py /srv/films/*.iso                several images, one line each

The exit status is 0 if everything is ok, 1 otherwise. See docs/dvd.md.
"""
import argparse
import os
import struct
import sys

SECTOR = 2048


def bcd(x): return (x >> 4) * 10 + (x & 15)


def iso_directory(f, lba, size):
    """Entries of an ISO 9660 directory: name -> (extent, size, is_directory)."""
    out = {}
    f.seek(lba * SECTOR)
    data = f.read(size)
    i = 0
    while i < len(data):
        length = data[i]
        if length == 0:  # records do not cross sector borders: skip to the next sector
            i = (i // SECTOR + 1) * SECTOR
            continue
        extent, = struct.unpack("<I", data[i + 2:i + 6])
        nbytes, = struct.unpack("<I", data[i + 10:i + 14])
        flags, name_len = data[i + 25], data[i + 32]
        name = data[i + 33:i + 33 + name_len].decode("latin1").split(";")[0].upper()
        out[name] = (extent, nbytes, bool(flags & 2))
        i += length
    return out


class Folder:
    def __init__(self, path):
        self.path = path
        self.names = {n.upper(): n for n in os.listdir(path)}

    def size(self, name):
        n = self.names.get(name)
        return os.path.getsize(os.path.join(self.path, n)) if n else None

    def read(self, name):
        with open(os.path.join(self.path, self.names[name]), "rb") as f:
            return f.read()


class Image:
    def __init__(self, path):
        self.f = open(path, "rb")
        self.f.seek(16 * SECTOR)
        pvd = self.f.read(SECTOR)
        if pvd[1:6] != b"CD001":
            raise ValueError("no ISO 9660 file system (a Blu-ray image? use playlists.py on the mounted image)")
        root = iso_directory(self.f, struct.unpack("<I", pvd[158:162])[0], struct.unpack("<I", pvd[166:170])[0])
        if "VIDEO_TS" not in root:
            raise ValueError("no VIDEO_TS folder")
        self.entries = iso_directory(self.f, root["VIDEO_TS"][0], root["VIDEO_TS"][1])

    def size(self, name):
        e = self.entries.get(name)
        return e[1] if e else None

    def read(self, name):
        e = self.entries[name]
        self.f.seek(e[0] * SECTOR)
        return self.f.read(e[1])


def open_source(path):
    if os.path.isdir(path):
        for sub in ("VIDEO_TS", "video_ts"):
            if os.path.isdir(os.path.join(path, sub)):
                return Folder(os.path.join(path, sub))
        return Folder(path)
    return Image(path)


def title_sets(src):
    """{number: (seconds of the longest program chain, bytes of the title VOBs)}"""
    out = {}
    for n in range(1, 100):
        name = f"VTS_{n:02d}_0.IFO"
        if src.size(name) is None:
            continue
        ifo = src.read(name)
        seconds = 0
        try:
            table = ifo[struct.unpack(">I", ifo[0xCC:0xD0])[0] * SECTOR:]
            for p in range(struct.unpack(">H", table[0:2])[0]):
                chain = table[struct.unpack(">I", table[8 + p * 8 + 4:8 + p * 8 + 8])[0]:]
                seconds = max(seconds, bcd(chain[4]) * 3600 + bcd(chain[5]) * 60 + bcd(chain[6]))
        except (struct.error, IndexError):
            seconds = 0
        size = sum(src.size(f"VTS_{n:02d}_{i}.VOB") or 0 for i in range(1, 10))
        out[n] = (seconds, size)
    return out


def hms(s): return f"{s // 3600}:{s % 3600 // 60:02d}:{s % 60:02d}"


def judge(sets):
    longest = max(sets, key=lambda n: (sets[n][0], sets[n][1]))
    largest = max(sets, key=lambda n: sets[n][1])
    seconds, size = sets[longest]
    rate = size * 8 / seconds / 1e6 if seconds else 0
    same = [n for n in sets if n != longest and abs(sets[n][0] - seconds) <= 1 and seconds > 600]
    if longest != largest and seconds > sets[largest][0]:
        verdict = "DECOY"
    elif rate and rate < 2.5 and seconds > 1800:
        verdict = "SUSPICIOUS"
    elif same:
        verdict = "SAME LENGTH"
    else:
        verdict = "ok"
    text = f"longest VTS_{longest:02d} {hms(seconds)} {size / 1e9:.2f} GB {rate:.1f} Mbit/s"
    if longest != largest:
        text += f" | most data VTS_{largest:02d} {hms(sets[largest][0])} {sets[largest][1] / 1e9:.2f} GB"
    if same:
        text += " | same length: " + ", ".join(f"VTS_{n:02d}" for n in same)
    return verdict, text


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("source", nargs="+", help="backup folder, VIDEO_TS folder or DVD image (.iso, .img)")
    p.add_argument("--list", action="store_true", help="also print every title set")
    a = p.parse_args()
    bad = False
    for path in a.source:
        label = os.path.basename(os.path.normpath(path))
        try:
            sets = title_sets(open_source(path))
        except (OSError, ValueError) as e:
            print(f"{'ERROR':11s} {label}: {e}")
            bad = True
            continue
        if not sets:
            print(f"{'ERROR':11s} {label}: no title sets found")
            bad = True
            continue
        verdict, text = judge(sets)
        bad = bad or verdict != "ok"
        print(f"{verdict:11s} {label}: {text}")
        if a.list:
            for n, (seconds, size) in sorted(sets.items()):
                print(f"{'':11s}   VTS_{n:02d}  {hms(seconds)}  {size / 1e9:6.2f} GB")
    sys.exit(1 if bad else 0)


if __name__ == "__main__":
    main()
