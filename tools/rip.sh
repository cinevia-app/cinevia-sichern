#!/usr/bin/env bash
# Read the disc in the drive, decrypted, into archive/<short-name>/backup and build the image.
#
# Usage: rip.sh [--no-image] [--keep-disc] <short-name> ["Title (Year)"]
#
#   rip.sh the-matrix "The Matrix (1999)"
#   rip.sh the-x-files-s01-d1 "The X-Files S01E01-E04"
#
# An HD DVD (HVDVD_TS) is handed to hd-dvd.sh, which writes a raw image and an MKV.
# A DVD (VIDEO_TS) is mirrored with dvdbackup and libdvdcss, a Blu-ray or 4K UHD disc with
# MakeMKV (makemkvcon backup --decrypt). The kind of disc is detected. Afterwards the disc is
# ejected and image.sh builds the image and its SHA-256.
#
#   --no-image    stop after reading
#   --keep-disc   do not eject
#
# The short name (a-z, 0-9, hyphens) names the folder, the image and the line in the inventory.
# Many HD DVDs carry an ordinary DVD on the back: if this reads a DVD instead, turn the disc over.
# The title is what Cinevia shows: "Title (Year)", for series "Show S01E01-E04".
# Settings: see config.example. Details: docs/dvd.md, docs/blu-ray.md, docs/4k-uhd.md,
# docs/hd-dvd.md.
# shellcheck source=SCRIPTDIR/common.sh
source "$(dirname "$0")/common.sh"

make_image=1; eject=1
while [ $# -gt 0 ]; do
  case "$1" in
    -h|--help) show_help "$0"; exit 0 ;;
    --no-image) make_image=0; shift ;;
    --keep-disc) eject=0; shift ;;
    --) shift; break ;;
    -*) die "unknown option $1 (see --help)" ;;
    *) break ;;
  esac
done
[ $# -ge 1 ] || { show_help "$0" >&2; exit 2; }
name="$1"; title="${2:-$1}"
check_name "$name"
need python3

dev="$(optical_device)" || die "no drive with a disc found (set DRIVE if it is not detected)"
dir="$ARCHIVE/$name"
[ -e "$dir/backup" ] && die "$dir/backup already exists"
mkdir -p "$dir"
mnt="$(disc_mount_point "$dev")"
if [ -z "$mnt" ] && [ "$OS" != Darwin ] && command -v udevadm >/dev/null 2>&1; then
  # A DVD or HD DVD has to be mounted to be recognised and compared; desktops do that themselves, servers do not.
  case "$(udevadm info -q property -n "$dev" 2>/dev/null || true)" in
    *ID_CDROM_MEDIA_DVD=1*|*ID_CDROM_MEDIA_HDDVD*=1*)
      if command -v udisksctl >/dev/null 2>&1; then udisksctl mount -b "$dev" >/dev/null 2>&1 || true; fi
      mnt="$(disc_mount_point "$dev")"
      [ -n "$mnt" ] || die "the disc in $dev is not mounted. Mount it (udisksctl mount -b $dev) and run again." ;;
  esac
fi
if [ -n "$mnt" ] && [ -d "$mnt/HVDVD_TS" ]; then
  if [ "$eject" = 1 ]; then DRIVE="$dev" exec "$TOOLS_DIR/hd-dvd.sh" "$name" "$title"
  else DRIVE="$dev" exec "$TOOLS_DIR/hd-dvd.sh" --keep-disc "$name" "$title"; fi
fi
start=$(date +%s)

finish() {
  inv_set "$name" title "$title" format "$1" backed_up_on "$(date +%F)"
  log "Read in $(( ($(date +%s) - start) / 60 )) minutes, format: $1"
  [ "$eject" = 0 ] || eject_disc "$dev"
  if [ "$make_image" = 1 ]; then exec "$TOOLS_DIR/image.sh" "$name"; fi
  exit 0
}

if [ -n "$mnt" ] && [ -d "$mnt/VIDEO_TS" ]; then
  # DVD: mirror VIDEO_TS decrypted, copy everything else (the DVD-ROM part) unchanged.
  need dvdbackup
  log "Reading DVD \"$title\" from $dev to $dir/backup"
  dvdbackup -M -p -i "$mnt" -o "$dir" -n backup 2>&1 | tr '\r' '\n' | { grep -v -E '^Copying .*[0-9]+%' || true; } | tee "$dir/dvdbackup.log" \
    || die "dvdbackup stopped (drive reset?), see $dir/dvdbackup.log"
  [ -d "$dir/backup/VIDEO_TS" ] || die "dvdbackup wrote no VIDEO_TS, see $dir/dvdbackup.log (is libdvdcss installed?)"
  for f in "$mnt"/*; do
    [ -e "$f" ] || continue
    [ "$(basename "$f")" = VIDEO_TS ] || cp -R "$f" "$dir/backup/" || die "copying $(basename "$f") failed"
  done
  # dvdbackup leaves out empty placeholders (VTS_01_0.VOB with 0 bytes); add them for a 1:1 copy.
  (cd "$mnt" && find VIDEO_TS -type f -size 0) | while IFS= read -r f; do
    [ -e "$dir/backup/$f" ] || : > "$dir/backup/$f"
  done
  # Complete? Every file must be as large as on the disc.
  tree_sizes "$mnt" > "$dir/disc.lst"
  tree_sizes "$dir/backup" > "$dir/backup.lst"
  if ! diff "$dir/disc.lst" "$dir/backup.lst" > "$dir/compare.txt"; then
    cat "$dir/compare.txt" >&2
    die "backup incomplete: clean the disc and try again"
  fi
  # dvdbackup fills unreadable blocks with zeros ("padding"); the sizes are right even then.
  pad=$(grep -c '^padding' "$dir/dvdbackup.log" || true)
  [ "$pad" -eq 0 ] || die "$pad unreadable sections were filled with zeros: this backup is not usable. Check disc and drive, see docs/dvd.md"
  # "Zero check failed" is a harmless libdvdread message about reserved fields of an IFO.
  if grep -v 'Zero check failed' "$dir/dvdbackup.log" | grep -i -E 'error|fail' >/dev/null; then
    warn "dvdbackup reported errors, check $dir/dvdbackup.log"
  fi
  finish "DVD"
fi

[ -x "$MAKEMKVCON" ] || die "makemkvcon not found (looked for $MAKEMKVCON). Install MakeMKV or set MAKEMKVCON, see docs/software.md"
log "Reading \"$title\" from $dev ($MAKEMKV_SOURCE) to $dir/backup. A Blu-ray takes 30 to 90 minutes."
"$MAKEMKVCON" backup --decrypt --cache="$MAKEMKV_CACHE" --noscan --progress=-same "$MAKEMKV_SOURCE" "$dir/backup" 2>&1 | tee "$dir/makemkv.log" \
  || warn "makemkvcon ended with an error status"
if [ ! -f "$dir/backup/BDMV/index.bdmv" ]; then
  if grep -qi -E 'libredrive|uhd|aacs ?2' "$dir/makemkv.log"; then
    echo "NOTE: this looks like a 4K UHD disc. It needs a drive in LibreDrive mode, see docs/4k-uhd.md." >&2
  fi
  die "MakeMKV produced no complete backup, see $dir/makemkv.log"
fi
# Read errors: MakeMKV reports them as "failed hash check" and carries on.
# Check these first; they also appear as "errors of type 'HashCheck Error'".
if grep -q 'failed hash check' "$dir/makemkv.log"; then
  die "MakeMKV could not read parts of the disc (failed hash check). Keep this attempt and read again: the bad spots differ between attempts, see docs/checking.md. Log: $dir/makemkv.log"
fi
# Drive disconnected or hung: MakeMKV reports "OS error" or "Failed to save" and still leaves a (hollow) backup.
if grep -q -E 'Failed to save|OS error|errors of type' "$dir/makemkv.log"; then
  die "the drive lost its connection while reading (OS error). Check USB and power, see docs/drives.md. Log: $dir/makemkv.log"
fi
if grep -qi -E 'error|failed' "$dir/makemkv.log"; then
  warn "MakeMKV reported errors. Check $dir/makemkv.log before you rely on this backup."
fi
if [ "$(head -c 8 "$dir/backup/BDMV/index.bdmv")" = INDX0300 ]; then finish "4K UHD"; else finish "Blu-ray"; fi
