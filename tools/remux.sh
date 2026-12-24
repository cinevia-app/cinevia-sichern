#!/usr/bin/env bash
# Write one playlist of a Blu-ray or 4K UHD backup as an MKV file, without re-encoding.
#
# Usage: remux.sh [--playlist N] [--title "Name"] [--to-library] <short-name>
#
#   remux.sh the-matrix                                   the largest playlist, named after the inventory title
#   remux.sh --playlist 801 star-wars-7                   a playlist you chose
#   remux.sh --playlist 800 --title "Show S05E01" show-s05-d1    one episode of a series disc
#
# All video, audio and subtitle tracks are copied unchanged, with the languages and chapters
# from the playlist. LPCM audio becomes FLAC (lossless; MKV cannot carry Blu-ray LPCM). The
# running time of the result is compared with the playlist.
#
# Cinevia plays the image itself; you need an MKV only for players that cannot read images,
# or to name the episodes of a series disc yourself when their order on the disc is not the
# broadcast order (docs/series.md).
#
#   --playlist N   playlist number (see playlists.py); default: the largest
#   --title NAME   file name without .mkv; default: the title in the inventory
#   --to-library   copy the MKV to LIBRARY (next to the images) and delete the local file
#
# Reads archive/<short-name>/backup or, if that is gone, mounts archive/<short-name>/<short-name>.img.
# Needs ffmpeg and ffprobe built with libbluray: ffmpeg -protocols | grep bluray
# shellcheck source=SCRIPTDIR/common.sh
source "$(dirname "$0")/common.sh"

playlist=""; title=""; to_library=0
while [ $# -gt 0 ]; do
  case "$1" in
    -h|--help) show_help "$0"; exit 0 ;;
    --playlist) [ $# -ge 2 ] || die "--playlist needs a number"; playlist="$2"; shift 2 ;;
    --title) [ $# -ge 2 ] || die "--title needs a name"; title="$2"; shift 2 ;;
    --to-library) to_library=1; shift ;;
    --) shift; break ;;
    -*) die "unknown option $1 (see --help)" ;;
    *) break ;;
  esac
done
[ $# -ge 1 ] || { show_help "$0" >&2; exit 2; }
name="$1"; check_name "$name"
need python3; need ffmpeg; need ffprobe
ffmpeg -hide_banner -protocols 2>/dev/null | grep -w bluray >/dev/null || die "this ffmpeg has no bluray protocol (built without libbluray), see docs/software.md"
[ "$to_library" = 0 ] || [ -n "$LIBRARY" ] || die "LIBRARY is not set, see config.example"

dir="$ARCHIVE/$name"; src="$dir/backup"
[ -n "$title" ] || title="$(inv_get "$name" title)"
title="$(printf '%s' "$title" | tr -d "':/\\\\\"*?<>|")"
[ -n "$title" ] || die "no title: pass --title or set one in the inventory"
mkv="$dir/$title.mkv"

mounted=0
cleanup() { if [ "$mounted" = 1 ]; then unmount_image; fi; rm -f "$dir/remux.args"; }
trap cleanup EXIT
if [ ! -f "$src/BDMV/index.bdmv" ]; then
  [ -f "$src/VIDEO_TS/VIDEO_TS.IFO" ] && die "$name is a DVD: Cinevia and most players read the DVD image directly"
  img="$dir/$name.img"
  [ -f "$img" ] || die "neither $src/BDMV nor $img found"
  mount_image "$img" || die "cannot mount $img without root on this system. Mount it yourself and point WORK_DIR at a folder where archive/$name/backup is that mount."
  mounted=1; src="$IMAGE_MNT"
  [ -f "$src/BDMV/index.bdmv" ] || die "$img holds no BDMV folder"
fi

if [ -z "$playlist" ]; then
  playlist="$(python3 -I "$TOOLS_DIR/playlists.py" "$src" --json | python3 -I -c 'import json, sys; print(int(json.load(sys.stdin)["main"]))')"
fi
python3 -I "$TOOLS_DIR/playlists.py" "$src" --playlist "$playlist" --json > "$dir/remux.json" || die "cannot read playlist $playlist"
log "Playlist $playlist"
ffprobe -v error -probesize 200M -analyzeduration 200M -playlist "$playlist" -show_entries stream=index,id,codec_name -of json "bluray:$src" > "$dir/ffprobe.json" 2>/dev/null \
  || die "ffprobe cannot read playlist $playlist"

# Map the tracks (PID from the playlist -> ffmpeg stream index), one ffmpeg argument per line.
python3 -I - "$dir/remux.json" "$dir/ffprobe.json" "$dir/chapters.txt" "$title" "$PREFERRED_LANGUAGE" > "$dir/remux.args" <<'PY' || die "mapping the tracks failed"
import json, sys
info, probe, chapters, title, preferred = sys.argv[1:]
d = json.load(open(info)); streams = json.load(open(probe))["streams"]
by_pid = {}
for x in streams:
    by_pid.setdefault(int(x["id"], 16), x)   # first hit: for TrueHD the HD track, not its AC-3 core
letter = {"video": "v", "audio": "a", "subtitles": "s"}
a = ["-map_metadata", "-1", "-metadata", f"title={title}"]
missing = []; default_audio = None
for kind in ("video", "audio", "subtitles"):
    n = 0
    for t in d["streams"][kind]:
        x = by_pid.get(t["pid"])
        if not x:
            missing.append(f"{kind} 0x{t['pid']:04x} {t['language']}"); continue
        a += ["-map", f"0:{x['index']}"]
        if t["language"]: a += [f"-metadata:s:{letter[kind]}:{n}", f"language={t['language']}"]
        if kind == "audio":
            if x["codec_name"] == "pcm_bluray": a += [f"-c:a:{n}", "flac"]
            a += [f"-metadata:s:a:{n}", f"title={t['codec']}"]
            if default_audio is None and preferred and t["language"] == preferred: default_audio = n
        a += [f"-disposition:{letter[kind]}:{n}", "0"]
        n += 1
    if kind == "video" and n == 0: sys.exit("no video track found")
a += ["-disposition:v:0", "default", f"-disposition:a:{default_audio or 0}", "default"]
with open(chapters, "w") as f:
    f.write(";FFMETADATA1\n")
    marks = [c for c in d["chapters"] if c < d["duration"] - 1] or [0]
    for i, c in enumerate(marks):
        end = marks[i + 1] if i + 1 < len(marks) else d["duration"]
        f.write(f"[CHAPTER]\nTIMEBASE=1/1000\nSTART={int(c * 1000)}\nEND={int(end * 1000)}\ntitle=Chapter {i + 1}\n")
for x in missing: print(f"WARNING: track not found: {x}", file=sys.stderr)
print("\n".join(a))
PY
args=()
while IFS= read -r line; do args+=("$line"); done < "$dir/remux.args"
want="$(python3 -I -c 'import json, sys; print(int(round(json.load(open(sys.argv[1]))["duration"])))' "$dir/remux.json")"

rm -f "$mkv"
log "Writing $title.mkv ($(( want / 60 )) min)"
start=$(date +%s)
ffmpeg -nostdin -hide_banner -loglevel error -stats -probesize 200M -analyzeduration 200M -playlist "$playlist" -i "bluray:$src" \
  -i "$dir/chapters.txt" -map_chapters 1 -c copy "${args[@]}" -f matroska "$mkv" 2> "$dir/remux.log" \
  || { tr '\r' '\n' < "$dir/remux.log" | tail -5 >&2; die "ffmpeg failed, see $dir/remux.log"; }
# The running time must match the playlist.
got="$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$mkv" | cut -d. -f1)"
diff=$(( got > want ? got - want : want - got ))
[ "$diff" -le 5 ] || die "the MKV runs $got s instead of $want s: incomplete"
log "MKV done in $(( ($(date +%s) - start) / 60 )) min: $(( $(file_size "$mkv") / 1000000 )) MB"

if [ "$to_library" = 1 ]; then
  need rsync
  remote=""; root="$LIBRARY"
  case "$LIBRARY" in /*) ;; *:*) remote="${LIBRARY%%:*}"; root="${LIBRARY#*:}" ;; esac
  chmod 644 "$mkv"
  # Hidden, simple name while copying (see file.sh), then rename.
  part=".$name.mkv.upload"
  rsync -a --partial --progress "$mkv" "${remote:+$remote:}$root/$part" || die "copying stopped. Run again with the same arguments."
  size="$(file_size "$mkv")"
  if [ -n "$remote" ]; then
    there="$(ssh -o BatchMode=yes "$remote" "mv -f '$root/$part' '$root/$title.mkv' && wc -c < '$root/$title.mkv'" | tr -d ' ')"
  else
    mv -f "$root/$part" "$root/$title.mkv"; there="$(file_size "$root/$title.mkv")"
  fi
  [ "$size" = "$there" ] || die "the size in the library differs"
  rm -f "$mkv"
  log "Done: $title.mkv is in the library"
else
  log "Done: $mkv"
fi
