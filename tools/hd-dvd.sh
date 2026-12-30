#!/usr/bin/env bash
# Read an HD DVD: a raw image of the whole disc, and from it the film as an MKV.
#
# Usage: hd-dvd.sh [--keep-disc] <short-name> ["Title (Year)"]
#
#   hd-dvd.sh miami-vice-hddvd "Miami Vice (2006)"
#
# rip.sh calls this by itself when the disc in the drive is an HD DVD. Results in archive/<short-name>/:
#
#   <Title (Year)> HD DVD.mkv    the film, decrypted, not re-encoded: this is what Cinevia plays
#   <short-name>.img             the whole disc, still ENCRYPTED: keep it as a master copy, do not file it
#
# "HD DVD" is added to the title, because the file name is the only thing that tells Cinevia the
# kind of disc. If the raw image is there already, it is used and no disc is needed.
# The film is the longest title. All of it is decoded once as a check (ffmpeg).
#
#   --keep-disc   do not eject
#
# With two drives connected set DRIVE to the HD DVD drive. Details: docs/hd-dvd.md.
# shellcheck source=SCRIPTDIR/common.sh
source "$(dirname "$0")/common.sh"

eject=1
while [ $# -gt 0 ]; do
  case "$1" in
    -h|--help) show_help "$0"; exit 0 ;;
    --keep-disc) eject=0; shift ;;
    -*) die "unknown option $1 (see --help)" ;;
    *) break ;;
  esac
done
[ $# -ge 1 ] || { show_help "$0" >&2; exit 2; }
name="$1"; check_name "$name"
need python3; need ffprobe; need ffmpeg
[ -x "$MAKEMKVCON" ] || die "makemkvcon not found (looked for $MAKEMKVCON). Install MakeMKV or set MAKEMKVCON, see docs/software.md"
title="${2:-}"; [ -n "$title" ] || title="$(inv_get "$name" title)"; [ -n "$title" ] || title="$name"
# The mark has to be in the file name (server 2.1 or newer)
case "$(printf '%s' "$title" | tr '[:upper:]' '[:lower:]')" in *"hd dvd"*|*hd-dvd*|*hddvd*) ;; *) title="$title HD DVD" ;; esac
dir="$ARCHIVE/$name"; img="$dir/$name.img"; mkv="$dir/$(file_title "$title").mkv"
[ ! -e "$mkv" ] || die "$mkv already exists"
start=$(date +%s); dev=""

if [ -e "$img" ]; then
  [ -f "$img.sha256" ] || die "$img has no .sha256 next to it: reading was interrupted. Remove the image and start again."
  log "Using the raw image that is already there: $img"
else
  dev="$(optical_device)" || die "no drive with a disc found (set DRIVE if it is not detected)"
  mnt="$(disc_mount_point "$dev")"
  [ -n "$mnt" ] || die "the disc in $dev is not mounted, so its kind cannot be checked"
  if [ ! -d "$mnt/HVDVD_TS" ]; then
    [ ! -d "$mnt/VIDEO_TS" ] || die "this is the DVD side of the disc. Turn it over and run again."
    die "no HD DVD in $dev (no HVDVD_TS folder)"
  fi
  mkdir -p "$dir"
  # The size as the disc states it: a raw image that is shorter is incomplete.
  if [ "$OS" = Darwin ]; then bytes="$(diskutil info "$dev" | sed -n 's/.*Disk Size:.*(\([0-9]*\) Bytes).*/\1/p')"
  else bytes="$(( $(cat "/sys/class/block/$(basename "$dev")/size") * 512 ))"; fi
  [ "${bytes:-0}" -gt 0 ] || die "the size of the disc in $dev is unknown"
  log "Reading \"$title\" from $dev to $img ($(( bytes / 1000000000 )) GB, about an hour)"
  dd if="$(raw_device "$dev")" of="$img" bs=1048576 2> "$dir/dd.log" || die "read error, see $dir/dd.log. Clean the disc, remove $img and try again."
  [ "$(file_size "$img")" = "$bytes" ] || die "the image is not as large as the disc ($bytes bytes), see $dir/dd.log"
  echo "$(sha256_of "$img")  $name.img" > "$img.sha256"
fi

# longest_title <log>: number and seconds of the longest title in the output of "makemkvcon -r info"
longest_title() {
  python3 -I - "$1" <<'PY'
import re, sys
d = {}
for line in open(sys.argv[1], errors="replace"):
    m = re.match(r'TINFO:(\d+),9,0,"(\d+):(\d+):(\d+)"', line)
    if m: d[int(m[1])] = int(m[2]) * 3600 + int(m[3]) * 60 + int(m[4])
if d: t = max(d, key=d.get); print(t, d[t])
PY
}

# From the image: the same picture and sound as from the disc, in minutes instead of an hour. If MakeMKV
# cannot open the image, the disc itself is the second try as long as it is in the drive.
source="iso:$img"; found=""
"$MAKEMKVCON" -r --cache="$MAKEMKV_CACHE" --minlength=600 info "$source" > "$dir/makemkv-info.log" 2>&1 || true
found="$(longest_title "$dir/makemkv-info.log")"
if [ -z "$found" ] && [ -n "$dev" ]; then
  number="$({ "$MAKEMKVCON" -r --cache=1 info disc:9999 2>/dev/null || true; } | awk -F, -v g="\"$(raw_device "$dev")\"" '/^DRV:/ && $NF==g {sub("DRV:","",$1); print $1; exit}')"
  if [ -n "$number" ]; then
    warn "MakeMKV cannot open the raw image, reading the film from the disc instead (another hour)"
    source="disc:$number"
    "$MAKEMKVCON" -r --cache="$MAKEMKV_CACHE" --minlength=600 info "$source" > "$dir/makemkv-info.log" 2>&1 || true
    found="$(longest_title "$dir/makemkv-info.log")"
  fi
fi
[ -n "$found" ] || die "MakeMKV finds no title longer than 10 minutes, see $dir/makemkv-info.log (key expired? docs/software.md)"
read -r number want <<< "$found"
log "The film is title $number, $(( want / 60 )) minutes. Writing the MKV"
part="$dir/mkv.part"
[ ! -e "$part" ] || die "$part is left over from an earlier run: remove it and start again"
mkdir "$part"
"$MAKEMKVCON" -r --cache="$MAKEMKV_CACHE" --minlength=600 --noscan --progress=-same mkv "$source" "$number" "$part" > "$dir/makemkv.log" 2>&1 \
  || die "MakeMKV stopped, see $dir/makemkv.log"
grep -q '^MSG:5036.*Copy complete. 1 titles saved' "$dir/makemkv.log" || die "MakeMKV did not save the film, see $dir/makemkv.log"
if grep -qi -E '^MSG.*(corrupt|invalid|OS error|SCSI error|MEDIUM ERROR|failed)' "$dir/makemkv.log"; then
  die "MakeMKV reported read errors, see $dir/makemkv.log"
fi

out=""
for f in "$part"/*.mkv; do [ ! -f "$f" ] || out="$f"; done
[ -n "$out" ] || die "MakeMKV left no MKV in $part"
height="$(ffprobe -v error -select_streams v:0 -show_entries stream=height -of csv=p=0 "$out" | tr -dc 0-9)"
[ "${height:-0}" -ge 720 ] || die "the picture has ${height:-no} lines: this is not the HD film"
got="$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$out" | cut -d. -f1)"
[ $(( got > want ? got - want : want - got )) -le 5 ] || die "the MKV runs $got seconds instead of $want"
log "Decoding the film once as a check ($height lines, $(( got / 60 )) minutes)"
# "non monotonically" comes from a 24 frame film stored in a 30 frame stream and is not a fault.
ffmpeg -nostdin -hide_banner -nostats -v warning -i "$out" -map 0:v -map 0:a -f null - 2>&1 \
  | { grep -v 'non monotonically' || true; } > "$dir/decode.log"
[ ! -s "$dir/decode.log" ] || warn "ffmpeg reported something while decoding. Check $dir/decode.log before you rely on this copy."
mv "$out" "$mkv"; rmdir "$part"
sha="$(sha256_of "$mkv")"
echo "$sha  $(basename "$mkv")" > "$mkv.sha256"
# The checksum in the inventory is that of the file Cinevia reads
inv_set "$name" title "$title" format "HD DVD" backed_up_on "$(date +%F)" image_gb "$(python3 -I -c 'import sys; print(f"{int(sys.argv[1]) / 1e9:.2f}")' "$(file_size "$img")")" sha256 "$sha"
if [ -n "$dev" ] && [ "$eject" = 1 ]; then eject_disc "$dev"; fi
log "Done in $(( ($(date +%s) - start) / 60 )) minutes: $mkv"
