#!/usr/bin/env bash
# shellcheck shell=bash
# Shared settings and helpers. Sourced by the other tools; not meant to be run on its own.
#
# Settings come from three places, later ones win:
#   1. the defaults below
#   2. the configuration file ($CINEVIA_SICHERN_CONFIG, default ~/.config/cinevia-sichern/config),
#      a shell file with lines like WORK_DIR="/Volumes/Work/disc-backup" (see config.example)
#   3. the environment (WORK_DIR=/tmp/x ./rip.sh ...)
set -euo pipefail

TOOLS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

SETTINGS="WORK_DIR LIBRARY LAYOUT MAKEMKVCON MAKEMKV_SOURCE MAKEMKV_CACHE DRIVE MKISOFS BURN_DEVICE BURN_SPEED PREFERRED_LANGUAGE"

# Remember what the environment set, read the file, then put the environment back on top.
for _name in $SETTINGS; do
  if [ -n "${!_name+set}" ]; then printf -v "_env_$_name" '%s' "${!_name}"; fi
done
CONFIG_FILE="${CINEVIA_SICHERN_CONFIG:-${XDG_CONFIG_HOME:-$HOME/.config}/cinevia-sichern/config}"
if [ -f "$CONFIG_FILE" ]; then
  # shellcheck source=/dev/null
  . "$CONFIG_FILE"
fi
for _name in $SETTINGS; do
  _saved="_env_$_name"
  if [ -n "${!_saved+set}" ]; then printf -v "$_name" '%s' "${!_saved}"; fi
done
unset _name _saved

# Working folder: archive/<short-name>/ per disc, the inventory and the check log.
WORK_DIR="${WORK_DIR:-$HOME/disc-backup}"
# Where finished images go: a local folder or host:/path (rsync over ssh). Empty: file.sh refuses to run.
LIBRARY="${LIBRARY:-}"
# archive: <LIBRARY>/archive/<short-name>/<short-name>.img    title: <LIBRARY>/<Title (Year)>.iso
LAYOUT="${LAYOUT:-archive}"
# First drive as MakeMKV counts them. On Linux also dev:/dev/sr0.
MAKEMKV_SOURCE="${MAKEMKV_SOURCE:-disc:0}"
# Read cache of MakeMKV in MB.
MAKEMKV_CACHE="${MAKEMKV_CACHE:-1024}"
# Device node of the optical drive. Empty: found automatically.
DRIVE="${DRIVE:-}"
# mkisofs or genisoimage. Empty: found automatically.
MKISOFS="${MKISOFS:-}"
BURN_SPEED="${BURN_SPEED:-4}"
BURN_DEVICE="${BURN_DEVICE:-}"
# ISO 639-2 code of the audio track remux.sh marks as default (ger, eng, fre ...). Empty: the first track.
PREFERRED_LANGUAGE="${PREFERRED_LANGUAGE:-}"
if [ -z "${MAKEMKVCON:-}" ]; then
  MAKEMKVCON="$(command -v makemkvcon || true)"
  [ -n "$MAKEMKVCON" ] || MAKEMKVCON="/Applications/MakeMKV.app/Contents/MacOS/makemkvcon"
fi

# shellcheck disable=SC2034  # used by the tools that source this file
ARCHIVE="$WORK_DIR/archive" CHECK_LOG="$WORK_DIR/check-log.csv"
INVENTORY="$WORK_DIR/existing.csv"

export SECTOR=2048
# Capacities in 2048-byte sectors. DVD-R DL is slightly smaller than DVD+R DL; the smaller value is used.
export BD25=12219392 BD50=24438784 BD100=48878592
export DVD5=2295104 DVD9=4171712

OS="$(uname -s)"

log()  { echo "$(date '+%Y-%m-%d %H:%M:%S') $*"; }
warn() { echo "WARNING: $*" >&2; }
die()  { echo "ERROR: $*" >&2; exit 1; }
need() { command -v "$1" >/dev/null 2>&1 || die "$1 not found. ${2:-See docs/software.md.}"; }

# Short names become folder and file names and the key of the inventory.
check_name() {
  [[ "$1" =~ ^[a-z0-9][a-z0-9-]*$ ]] || die "short name '$1': use only a-z, 0-9 and hyphens (for example the-matrix)"
}

# file_title <title>: without the characters that do not belong in a file name.
file_title() { printf '%s' "$1" | tr -d "':/\\\\\"*?<>|"; }

file_size() { python3 -I -c 'import os, sys; print(os.path.getsize(sys.argv[1]))' "$1"; }

sha256_of() {
  if command -v sha256sum >/dev/null 2>&1; then sha256sum "$1" | cut -d' ' -f1
  else shasum -a 256 "$1" | cut -d' ' -f1; fi
}

# Inventory (existing.csv): inv_get <short-name> <column>, inv_set <short-name> <column> <value> [...]
inv_get() { python3 -I "$TOOLS_DIR/inventory.py" --file "$INVENTORY" get "$@"; }
inv_set() { python3 -I "$TOOLS_DIR/inventory.py" --file "$INVENTORY" set "$@"; }

# tree_sizes <folder>: "size path" per file, sorted by path. tree_by_size: paths only, smallest first.
tree_sizes() {
  python3 -I - "$1" <<'PY'
import os, sys
root = sys.argv[1]; out = []
for d, _, files in os.walk(root):
    for f in files:
        p = os.path.join(d, f)
        out.append((os.path.relpath(p, root), os.path.getsize(p)))
for p, s in sorted(out): print(s, p)
PY
}

# Device node of the optical drive that holds a disc.
optical_device() {
  local d info
  if [ -n "$DRIVE" ]; then echo "$DRIVE"; return 0; fi
  if [ "$OS" = Darwin ]; then
    # "Optical Media Type" stays empty after a USB reset, so look for an optical drive with a disc size above zero.
    for d in $(diskutil list | awk '/^\/dev\/disk[0-9]+ /{print $1}'); do
      info="$(diskutil info "$d" 2>/dev/null)" || continue
      case "$info" in *"Optical Drive Type"*) ;; *) continue ;; esac
      if [[ "$info" =~ Disk\ Size:\ +[1-9] ]]; then echo "$d"; return 0; fi
    done
  else
    for d in /dev/sr[0-9]*; do
      [ -b "$d" ] || continue
      if command -v udevadm >/dev/null 2>&1; then
        info="$(udevadm info -q property -n "$d" 2>/dev/null || true)"
        case "$info" in *ID_CDROM_MEDIA=1*) echo "$d"; return 0 ;; esac
      else
        echo "$d"; return 0
      fi
    done
  fi
  return 1
}

# Where the disc in <device> is mounted; empty if it is not.
disc_mount_point() {
  if [ "$OS" = Darwin ]; then
    diskutil info "$1" 2>/dev/null | sed -n 's/^ *Mount Point: *//p'
  else
    findmnt -n -f -o TARGET --source "$1" 2>/dev/null || true
  fi
}

# Device node to read raw sectors from.
raw_device() {
  case "$OS:$1" in Darwin:/dev/disk*) echo "/dev/r${1#/dev/}" ;; *) echo "$1" ;; esac
}

# Never fails; says so if the disc stays in.
eject_disc() {
  if [ "$OS" = Darwin ]; then
    diskutil eject "$1" >/dev/null 2>&1 && return 0
    # A DVD-Video volume can be held by the system ("Unmount was dissented"); then only a forced unmount helps.
    { diskutil unmountDisk force "$1" && diskutil eject "$1"; } >/dev/null 2>&1 && return 0
    warn "could not eject the disc. By hand: diskutil unmountDisk force $1; diskutil eject $1"
  else
    eject "$1" >/dev/null 2>&1 || warn "could not eject the disc. By hand: eject $1"
  fi
  return 0
}

# mount_image <image>: mounts read-only and sets IMAGE_MNT. Returns 1 if this system offers no way without root.
# unmount_image undoes it. One image at a time.
IMAGE_MNT=""; _image_dev=""; _image_how=""
mount_image() {
  local img="$1" out
  if [ "$OS" = Darwin ]; then
    _image_dev="$(hdiutil attach -nomount -readonly -imagekey diskimage-class=CRawDiskImage "$img" 2>/dev/null | awk 'NR==1{print $1}')"
    [ -n "$_image_dev" ] || return 1
    IMAGE_MNT="$(mktemp -d "${TMPDIR:-/tmp}/cinevia-sichern.XXXXXX")"
    if mount -t udf -o rdonly,nobrowse "$_image_dev" "$IMAGE_MNT" 2>/dev/null \
       || mount -t cd9660 -o rdonly,nobrowse "$_image_dev" "$IMAGE_MNT" 2>/dev/null; then
      _image_how=hdiutil; return 0
    fi
    hdiutil detach "$_image_dev" >/dev/null 2>&1 || true
    rmdir "$IMAGE_MNT" 2>/dev/null || true
    IMAGE_MNT=""; return 1
  fi
  if [ "$(id -u)" = 0 ]; then
    IMAGE_MNT="$(mktemp -d "${TMPDIR:-/tmp}/cinevia-sichern.XXXXXX")"
    if mount -o loop,ro "$img" "$IMAGE_MNT" 2>/dev/null; then _image_how=root; return 0; fi
    rmdir "$IMAGE_MNT" 2>/dev/null || true
    IMAGE_MNT=""; return 1
  fi
  if command -v udisksctl >/dev/null 2>&1; then
    out="$(udisksctl loop-setup -r -f "$img" 2>/dev/null)" || return 1
    _image_dev="$(echo "$out" | sed -n 's/.* as \(\/dev\/loop[0-9]*\).*/\1/p')"
    [ -n "$_image_dev" ] || return 1
    out="$(udisksctl mount -b "$_image_dev" 2>/dev/null)" || { udisksctl loop-delete -b "$_image_dev" >/dev/null 2>&1 || true; return 1; }
    IMAGE_MNT="$(echo "$out" | sed -n 's/^Mounted [^ ]* at \(.*\)$/\1/p' | sed 's/\.$//')"
    [ -n "$IMAGE_MNT" ] || return 1
    _image_how=udisks; return 0
  fi
  return 1
}
unmount_image() {
  case "$_image_how" in
    hdiutil)
      umount "$IMAGE_MNT" 2>/dev/null || diskutil unmount force "$IMAGE_MNT" >/dev/null 2>&1 || true
      hdiutil detach "$_image_dev" >/dev/null 2>&1 || hdiutil detach -force "$_image_dev" >/dev/null 2>&1 || true
      rmdir "$IMAGE_MNT" 2>/dev/null || true ;;
    root)
      umount "$IMAGE_MNT" 2>/dev/null || true
      rmdir "$IMAGE_MNT" 2>/dev/null || true ;;
    udisks)
      udisksctl unmount -b "$_image_dev" >/dev/null 2>&1 || true
      udisksctl loop-delete -b "$_image_dev" >/dev/null 2>&1 || true ;;
  esac
  IMAGE_MNT=""; _image_dev=""; _image_how=""
}

# The first comment block of a script is its help text.
show_help() { sed -n '2,/^[^#]/{/^#/!d;/^# shellcheck /d;s/^# \{0,1\}//;p;}' "$1"; }
