#!/usr/bin/env bash
# Burn archive/<short-name>/<short-name>.img to a blank disc and read the disc back completely.
#
# Usage: burn.sh <short-name>
#
# Optional step: the image in your archive is the backup, a burned disc is a copy to play.
# Before burning the image is checked against its SHA-256. Burning uses cdrecord at a low
# speed (BURN_SPEED, default 4x: discs burned slowly read better in other drives), then
# verify.sh --disc reads the result back and compares it.
#
# The inventory names the blank disc the image fits on (target_medium). BURN_DEVICE is the
# cdrecord device: on macOS IOBDServices (Blu-ray writer) or IODVDServices, on Linux /dev/sr0.
# See docs/checking.md.
# shellcheck source=SCRIPTDIR/common.sh
source "$(dirname "$0")/common.sh"

case "${1:-}" in -h|--help) show_help "$0"; exit 0 ;; "") show_help "$0" >&2; exit 2 ;; -*) die "unknown option $1 (see --help)" ;; esac
name="$1"; check_name "$name"
need python3
need cdrecord "It is part of cdrtools, see docs/software.md."
img="$ARCHIVE/$name/$name.img"
[ "$(inv_get "$name" format)" != "HD DVD" ] || die "$name is an HD DVD: there are no blank discs a burned copy would play from"
[ -f "$img" ] || die "$img is missing (fetch it back from your library first)"
want="$(inv_get "$name" sha256)"; medium="$(inv_get "$name" target_medium)"
[ -n "$want" ] || die "$name has no SHA-256 in the inventory"
if [ -z "$BURN_DEVICE" ]; then
  if [ "$OS" = Darwin ]; then BURN_DEVICE=IOBDServices; else BURN_DEVICE="${DRIVE:-/dev/sr0}"; fi
fi

log "Checking the image against its SHA-256"
[ "$(sha256_of "$img")" = "$want" ] || die "the image is damaged (SHA-256 does not match): restore it from your second copy"
log "Insert a blank disc: ${medium:-see docs/checking.md}. Then press Enter."
read -r _
log "Burning with cdrecord at ${BURN_SPEED}x"
cdrecord -v -sao speed="$BURN_SPEED" driveropts=burnfree dev="$BURN_DEVICE" "$img" || die "burning failed"
inv_set "$name" burned_on "$(date +%F)"
log "Waiting for the drive, then reading the disc back"
dev=""
for _ in $(seq 1 60); do
  dev="$(optical_device || true)"
  [ -z "$dev" ] || break
  sleep 5
done
[ -n "$dev" ] || die "the drive did not come back with the disc. Reinsert it and run: verify.sh --disc $name"
exec "$TOOLS_DIR/verify.sh" --disc "$name" "$dev"
