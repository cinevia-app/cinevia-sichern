#!/usr/bin/env bash
# File a finished image in your library, the folder Cinevia reads, and check it there.
#
# Usage: file.sh <short-name>
#
# LIBRARY is a local folder (a mounted disk or share) or host:/path, reached with rsync over
# ssh. Two layouts, both read by Cinevia (docs/filing.md):
#
#   LAYOUT=archive (default)
#     <LIBRARY>/archive/<short-name>/<short-name>.img
#     <LIBRARY>/archive/<short-name>/<short-name>.img.sha256
#     <LIBRARY>/existing.csv        the inventory: Cinevia takes title and year from it
#   LAYOUT=title
#     <LIBRARY>/<Title (Year)>.iso
#     <LIBRARY>/<Title (Year)>.iso.sha256
#
# For an HD DVD the MKV is filed as "<Title (Year)> HD DVD.mkv" in both layouts, because Cinevia tells an
# HD DVD by the file name. The encrypted raw image stays in your working folder (docs/hd-dvd.md).
#
# After copying, the SHA-256 is computed again at the destination and compared. Only then the
# inventory gets filed_on. An interrupted copy continues when you run the command again.
# Add <LIBRARY> (or <LIBRARY>/archive) as a source in Cinevia; new files are picked up by the
# next scan.
# shellcheck source=SCRIPTDIR/common.sh
source "$(dirname "$0")/common.sh"

case "${1:-}" in -h|--help) show_help "$0"; exit 0 ;; "") show_help "$0" >&2; exit 2 ;; -*) die "unknown option $1 (see --help)" ;; esac
name="$1"; check_name "$name"
need python3; need rsync
[ -n "$LIBRARY" ] || die "LIBRARY is not set (a folder or host:/path), see config.example"
img="$ARCHIVE/$name/$name.img"; hd_dvd=0
if [ "$(inv_get "$name" format)" = "HD DVD" ]; then
  hd_dvd=1; img="$ARCHIVE/$name/$(file_title "$(inv_get "$name" title)").mkv"
fi
[ -f "$img" ] || die "$img is missing"
want="$(inv_get "$name" sha256)"
[ -n "$want" ] || die "$name has no SHA-256 in the inventory (run image.sh, for an HD DVD hd-dvd.sh)"

case "$LAYOUT" in
  archive) sub="archive/$name"; target="$name.img" ;;
  title)
    # Characters that do not belong in a file name are dropped; Cinevia reads "Title (Year)" from the rest.
    title="$(file_title "$(inv_get "$name" title)")"
    [ -n "$title" ] || die "$name has no title in the inventory"
    sub=""; target="$title.iso" ;;
  *) die "LAYOUT must be archive or title, not '$LAYOUT'" ;;
esac
[ "$hd_dvd" = 0 ] || target="$(basename "$img")"

remote=""; root="$LIBRARY"
case "$LIBRARY" in
  /*) ;;
  *:*) remote="${LIBRARY%%:*}"; root="${LIBRARY#*:}" ;;
esac
dest="$root${sub:+/$sub}"
on_library() { if [ -n "$remote" ]; then ssh -o BatchMode=yes "$remote" "$1"; else sh -c "$1"; fi; }
q() { printf "'%s'" "$1"; }   # titles lose their apostrophes above, paths are quoted whole

sums="$(mktemp "${TMPDIR:-/tmp}/cinevia-sichern.XXXXXX")"
trap 'rm -f "$sums"' EXIT
echo "$want  $target" > "$sums"
chmod 644 "$img" "$sums"

on_library "mkdir -p $(q "$dest")" || die "cannot reach the library $LIBRARY"
log "Copying $name ($(( $(file_size "$img") / 1000000000 )) GB) to $LIBRARY${sub:+/$sub}/$target"
start=$(date +%s)
# Upload under a hidden, simple name and rename afterwards: Cinevia skips hidden files, an interrupted
# copy continues under the same name, and titles with spaces never reach rsync's remote side.
part=".$name.upload"
rsync -a --partial --progress "$img" "${remote:+$remote:}$dest/$part" || die "copying stopped. Run the command again: rsync continues."
rsync -a "$sums" "${remote:+$remote:}$dest/$part.sha256" || die "copying the checksum file failed"
on_library "mv -f $(q "$dest/$part") $(q "$dest/$target") && mv -f $(q "$dest/$part.sha256") $(q "$dest/$target.sha256")" || die "renaming in the library failed"
log "Copied in $(( ($(date +%s) - start) / 60 )) minutes, computing the SHA-256 in the library"
got="$(on_library "if command -v sha256sum >/dev/null 2>&1; then sha256sum $(q "$dest/$target"); else shasum -a 256 $(q "$dest/$target"); fi" | cut -d' ' -f1)"
[ "$got" = "$want" ] || die "the SHA-256 in the library differs (${got:-nothing read}): copy again"
inv_set "$name" filed_on "$(date +%F)" filed_as "${sub:+$sub/}$target"
if [ "$LAYOUT" = archive ]; then
  rsync -a "$INVENTORY" "${remote:+$remote:}$root/existing.csv" || warn "could not copy the inventory to $LIBRARY/existing.csv"
fi
log "Done: $name is in the library and its checksum matches"
