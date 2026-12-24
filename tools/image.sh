#!/usr/bin/env bash
# Build the image archive/<short-name>/<short-name>.img from the decrypted backup folder,
# compare its content with the folder and store the SHA-256.
#
# Usage: image.sh <short-name> [VOLUME_LABEL]
#
# DVD (backup/VIDEO_TS):  a standard DVD-Video image (UDF 1.02 + ISO 9660) with mkisofs or
#                         genisoimage (-dvd-video -udf).
# Blu-ray, 4K UHD (backup/BDMV):
#   macOS   a UDF 2.50 image made with the system's newfs_udf, the file system of a real
#           Blu-ray; it can be burned to BD-R and plays in standalone players.
#   Linux   a UDF 1.02 + ISO 9660 image made with mkisofs or genisoimage. Cinevia and software
#           players read it. For a disc that must play in a standalone player build the
#           image on macOS.
# The folders AACS and MAKEMKV are left out: the content is decrypted, they are not needed.
#
# Writes <short-name>.img.sha256 next to the image and size, target medium and SHA-256 into
# the inventory. Details: docs/checking.md, docs/filing.md.
# shellcheck source=SCRIPTDIR/common.sh
source "$(dirname "$0")/common.sh"

case "${1:-}" in -h|--help) show_help "$0"; exit 0 ;; "") show_help "$0" >&2; exit 2 ;; -*) die "unknown option $1 (see --help)" ;; esac
name="$1"; check_name "$name"
need python3
dir="$ARCHIVE/$name"; src="$dir/backup"; img="$dir/$name.img"
label="${2:-$(echo "$name" | tr '[:lower:]' '[:upper:]' | tr -c 'A-Z0-9_\n' '_' | cut -c1-30)}"
[ -e "$img" ] && die "$img already exists"

find_mkisofs() {
  if [ -z "$MKISOFS" ]; then MKISOFS="$(command -v mkisofs || command -v genisoimage || true)"; fi
  [ -n "$MKISOFS" ] || die "mkisofs or genisoimage not found, see docs/software.md"
}

# compare_with_image <exclude options for diff ...>: mounts $img and compares it with $src.
compare_with_image() {
  if ! mount_image "$img"; then
    warn "cannot mount the image without root on this system, so its content was not compared with the backup folder. Compare by hand: sudo mount -o loop,ro $img /mnt && diff -rq $src /mnt"
    return 0
  fi
  local rc=0
  diff -rq "$@" "$src" "$IMAGE_MNT" || rc=1
  unmount_image
  [ $rc -eq 0 ] || die "the content of the image differs from the backup folder"
}

if [ -f "$src/VIDEO_TS/VIDEO_TS.IFO" ]; then
  find_mkisofs
  log "Building the DVD image with $(basename "$MKISOFS")"
  # -D: keep deep folders (PC extras on some DVDs go seven levels down); without it the comparison below fails.
  "$MKISOFS" -quiet -dvd-video -udf -D -V "$label" -o "$img" "$src" 2> "$dir/image.log" || { cat "$dir/image.log" >&2; rm -f "$img"; die "$(basename "$MKISOFS") failed"; }
  sectors=$(( $(file_size "$img") / SECTOR ))
  if   [ "$sectors" -le "$DVD5" ]; then medium="DVD-R or DVD+R 4.7 GB"
  elif [ "$sectors" -le "$DVD9" ]; then medium="DVD+R DL 8.5 GB"
  else medium="BD-R 25 GB (as data, not DVD-Video)"; fi
  compare_with_image
elif [ -f "$src/BDMV/index.bdmv" ]; then
  # Space needed: every file rounded up to 2048 bytes, without AACS and MAKEMKV.
  read -r files data < <(tree_sizes "$src" | awk '$2 !~ /^(AACS|MAKEMKV)\// { n++; s += int(($1 + 2047) / 2048) } END { print n + 0, s + 0 }')
  # At least: data + file entries + 32 MB metadata area + 16 MB housekeeping.
  min=$(( data + files * 4 + 16384 + 8192 ))
  if   [ "$min" -le "$BD25" ];  then medium="BD-R 25 GB"; cap=$BD25
  elif [ "$min" -le "$BD50" ];  then medium="BD-R DL 50 GB"; cap=$BD50
  elif [ "$min" -le "$BD100" ]; then medium="BD-R XL 100 GB"; cap=$BD100
  else die "content too large for any disc ($(( min * SECTOR / 1000000000 )) GB)"; fi
  if [ "$OS" = Darwin ]; then
    # 2 % headroom, but never larger than the disc.
    want=$(( data + data / 50 + 131072 ))
    sectors=$(( want < cap ? want : cap ))
    log "Content: $files files, $(( data * SECTOR / 1000000 )) MB. Image: $(( sectors * SECTOR / 1000000 )) MB, fits on $medium"
    mkfile -n $(( sectors * SECTOR )) "$img"
    udf_dev="$(hdiutil attach -nomount -imagekey diskimage-class=CRawDiskImage "$img" 2>/dev/null | awk 'NR==1{print $1}')"
    [ -n "$udf_dev" ] || { rm -f "$img"; die "hdiutil could not attach the new image file"; }
    udf_mnt="$(mktemp -d "${TMPDIR:-/tmp}/cinevia-sichern.XXXXXX")"
    cleanup() {
      umount "$udf_mnt" 2>/dev/null || diskutil unmount force "$udf_mnt" >/dev/null 2>&1 || true
      hdiutil detach "$udf_dev" >/dev/null 2>&1 || hdiutil detach -force "$udf_dev" >/dev/null 2>&1 || true
      rmdir "$udf_mnt" 2>/dev/null || true
    }
    failed() { cleanup; rm -f "$img"; die "$*"; }
    trap cleanup EXIT
    # A large metadata area from the start: the default is 32 blocks, and the macOS UDF driver damages the
    # file system when that area has to grow on a nearly full image.
    newfs_udf -r 2.50 -b 2048 --meta-part-init-size 16384 --meta-part-alloc-unit 256 -v "$label" "$udf_dev" >/dev/null || failed "newfs_udf failed"
    mount -t udf -o nobrowse "$udf_dev" "$udf_mnt" || failed "cannot mount the new image"
    mkdir -p "$udf_mnt/.fseventsd" && touch "$udf_mnt/.fseventsd/no_log" "$udf_mnt/.metadata_never_index"
    # Folders and small files first, the large stream files last (ascending by size).
    (cd "$src" && find . -type d ! -path './AACS*' ! -path './MAKEMKV*' ! -name .) | while IFS= read -r d; do mkdir -p "$udf_mnt/$d"; done
    tree_sizes "$src" | sort -n | cut -d' ' -f2- | { grep -v -E '^(AACS|MAKEMKV)/' || true; } > "$dir/image.lst"
    while IFS= read -r f; do
      COPYFILE_DISABLE=1 cp -X "$src/$f" "$udf_mnt/$f" || failed "copying $f into the image failed"
    done < "$dir/image.lst"
    rm -f "$dir/image.lst"
    # Remove what macOS leaves behind.
    find "$udf_mnt" -name '._*' -delete
    rm -rf "$udf_mnt/.fseventsd" "$udf_mnt/.Spotlight-V100" "$udf_mnt/.Trashes" "$udf_mnt/.metadata_never_index" "$udf_mnt/.DS_Store"
    diff -rq -x AACS -x MAKEMKV "$src" "$udf_mnt" || failed "the content of the image differs from the backup folder"
    sync; cleanup; trap - EXIT
  else
    find_mkisofs
    # Files of 4 GiB and more: genisoimage and mkisofs name the option differently.
    if "$MKISOFS" -version 2>&1 | grep -i genisoimage >/dev/null; then big=-allow-limited-size; else big="-iso-level 3"; fi
    grafts=()
    for f in "$src"/*; do
      case "$(basename "$f")" in AACS|MAKEMKV) continue ;; esac
      if [ -d "$f" ]; then grafts+=("$(basename "$f")/=$f"); else grafts+=("$(basename "$f")=$f"); fi
    done
    log "Content: $files files, $(( data * SECTOR / 1000000 )) MB. Building the image with $(basename "$MKISOFS")"
    # shellcheck disable=SC2086  # $big holds one or two words on purpose
    "$MKISOFS" -quiet -udf $big -D -V "$label" -graft-points -o "$img" "${grafts[@]}" 2> "$dir/image.log" || { cat "$dir/image.log" >&2; rm -f "$img"; die "$(basename "$MKISOFS") failed"; }
    sectors=$(( $(file_size "$img") / SECTOR ))
    compare_with_image -x AACS -x MAKEMKV
  fi
else
  die "$src holds neither VIDEO_TS/VIDEO_TS.IFO nor BDMV/index.bdmv. Run rip.sh first."
fi

sha="$(sha256_of "$img")"
echo "$sha  $name.img" > "$img.sha256"
chmod 644 "$img" "$img.sha256"
gb="$(python3 -I -c 'import sys; print(f"{int(sys.argv[1]) * 2048 / 1e9:.2f}")' "$sectors")"
inv_set "$name" image_gb "$gb" image_sectors "$sectors" target_medium "$medium" sha256 "$sha"
log "Done: $img ($gb GB, $medium)"
log "SHA-256 $sha"
