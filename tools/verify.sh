#!/usr/bin/env bash
# Check a backup against its SHA-256.
#
# Usage: verify.sh <short-name>                    the image in archive/<short-name>/ (HD DVD: MKV and raw image)
#        verify.sh --all                           every image in archive/
#        verify.sh --disc <short-name> [device]    the burned disc in the drive
#        verify.sh --file <path>                   any file against <path>.sha256 next to it
#
# --disc reads the whole disc sector by sector, compares it with the SHA-256 of the image and
# notes slow spots: a disc that still reads correctly but slowly in places is ageing.
# Results:  ok | ok, slow spots (watch / burn again soon) | READ ERROR | MISMATCH
# Every check is appended to check-log.csv; the latest result is in the inventory.
# The exit status is 0 only if everything checked is ok.
# Do this once a year for burned discs and for the copies in your library, see docs/checking.md.
# shellcheck source=SCRIPTDIR/common.sh
source "$(dirname "$0")/common.sh"

record() {   # record <short-name> <what> <result> <gb> <seconds> <sha256>
  mkdir -p "$WORK_DIR"
  [ -f "$CHECK_LOG" ] || echo "date;short_name;checked;result;read_gb;seconds;sha256" > "$CHECK_LOG"
  echo "$(date +%F);$1;$2;$3;$4;$5;$6" >> "$CHECK_LOG"
}

# An HD DVD is two files, each with its own .sha256: the MKV and the encrypted raw image.
check_hd_dvd() {
  local name="$1" f start got rc=0 n=0 result="ok (HD DVD)"
  for f in "$ARCHIVE/$name"/*.mkv "$ARCHIVE/$name/$name.img"; do
    if [ ! -f "$f" ] || [ ! -f "$f.sha256" ]; then continue; fi
    n=$((n + 1)); start=$(date +%s); got="$(sha256_of "$f")"
    if [ "$got" = "$(cut -d' ' -f1 "$f.sha256")" ]; then
      record "$name" "${f##*.}" ok "" $(( $(date +%s) - start )) "$got"; log "$name: ${f##*/} ok"
    else
      record "$name" "${f##*.}" MISMATCH "" $(( $(date +%s) - start )) "$got"; result="MISMATCH (${f##*.})"; rc=1
      log "$name: MISMATCH - ${f##*/} is damaged, restore it from your second copy"
    fi
  done
  [ "$n" -gt 0 ] || { warn "$name: no file with a .sha256 in $ARCHIVE/$name"; return 1; }
  inv_set "$name" checked_on "$(date +%F)" check_result "$result"
  return $rc
}

check_image() {
  local name="$1" img="$ARCHIVE/$1/$1.img" want got start
  if [ "$(inv_get "$name" format)" = "HD DVD" ]; then check_hd_dvd "$name"; return; fi
  [ -f "$img" ] || { warn "$name: $img is missing"; return 1; }
  want="$(inv_get "$name" sha256)"
  [ -n "$want" ] || want="$(cut -d' ' -f1 "$img.sha256" 2>/dev/null || true)"
  [ -n "$want" ] || { warn "$name: no SHA-256 in the inventory and no $name.img.sha256"; return 1; }
  start=$(date +%s)
  got="$(sha256_of "$img")"
  if [ "$got" = "$want" ]; then
    record "$name" image ok "" $(( $(date +%s) - start )) "$got"
    inv_set "$name" checked_on "$(date +%F)" check_result "ok (image)"
    log "$name: image ok"
  else
    record "$name" image MISMATCH "" $(( $(date +%s) - start )) "$got"
    inv_set "$name" checked_on "$(date +%F)" check_result "MISMATCH (image)"
    log "$name: MISMATCH - the image is damaged, restore it from your second copy"
    return 1
  fi
}

check_disc() {
  local name="$1" dev="${2:-}" sectors want out status gb secs got result
  [ -n "$dev" ] || dev="$(optical_device)" || die "no drive with a disc found (set DRIVE if it is not detected)"
  sectors="$(inv_get "$name" image_sectors)"; want="$(inv_get "$name" sha256)"
  if [ -z "$sectors" ] || [ -z "$want" ]; then die "$name has no sector count or SHA-256 in the inventory"; fi
  log "Checking $name on $dev: reading $(( sectors * SECTOR / 1000000000 )) GB"
  out="$(python3 -I - "$(raw_device "$dev")" "$sectors" <<'PY'
import hashlib, os, sys, time
dev, total = sys.argv[1], int(sys.argv[2]); SECTOR = 2048; CHUNK = 512   # 1 MB per read
try: fd = os.open(dev, os.O_RDONLY)
except OSError as e: sys.exit(f"cannot open {dev}: {e.strerror}")
h = hashlib.sha256(); t0 = time.time(); lba = 0; slow = []
while lba < total:
    n = min(CHUNK, total - lba); t = time.time()
    try:
        os.lseek(fd, lba * SECTOR, 0); d = os.read(fd, n * SECTOR)
        if len(d) != n * SECTOR: raise OSError("short read")
    except OSError:
        print(f"READERROR;{lba * SECTOR / 1e9:.2f};{int(time.time() - t0)};-"); sys.exit(0)
    # Do not judge the first 64 MB (the drive is spinning up); remember where every slow spot is.
    if time.time() - t > 2 and lba >= 32768: slow.append(f"{lba * SECTOR / 1e9:.1f}")
    h.update(d); lba += n
    if lba % (CHUNK * 2048) == 0: print(f"  {lba * SECTOR / 1e9:5.1f} GB", file=sys.stderr, flush=True)
if slow: print("  slow spots at GB: " + ", ".join(slow), file=sys.stderr)
print(f"OK{len(slow)};{lba * SECTOR / 1e9:.2f};{int(time.time() - t0)};{h.hexdigest()}")
PY
)" || die "cannot read from $dev (on Linux your user needs read access to the device, usually the group cdrom)"
  IFS=';' read -r status gb secs got <<< "$out"
  if [ "$status" = READERROR ]; then result="READ ERROR at $gb GB - burn again"
  elif [ "$got" != "$want" ]; then result="MISMATCH - burn again"
  elif [ "${status#OK}" -ge 4 ]; then result="ok, but ${status#OK} slow spots - burn again soon"
  elif [ "${status#OK}" -ge 1 ]; then result="ok (${status#OK} slow spot(s), watch)"
  else result="ok"; fi
  record "$name" disc "$result" "$gb" "$secs" "$got"
  inv_set "$name" checked_on "$(date +%F)" check_result "$result"
  log "Result: $result ($gb GB in $(( secs / 60 )) min)"
  case "$result" in ok*) return 0 ;; *) return 1 ;; esac
}

check_file() {
  local f="$1" want got
  [ -f "$f" ] || die "$f not found"
  [ -f "$f.sha256" ] || die "$f.sha256 not found"
  want="$(cut -d' ' -f1 "$f.sha256")"
  got="$(sha256_of "$f")"
  if [ "$got" = "$want" ]; then log "$f: ok"; else log "$f: MISMATCH"; return 1; fi
}

need python3
case "${1:-}" in
  -h|--help) show_help "$0"; exit 0 ;;
  "") show_help "$0" >&2; exit 2 ;;
  --all)
    rc=0; n=0
    for d in "$ARCHIVE"/*/; do
      name="$(basename "$d")"
      [ -f "$d$name.img" ] || [ "$(inv_get "$name" format)" = "HD DVD" ] || continue
      n=$((n + 1)); check_image "$name" || rc=1
    done
    [ "$n" -gt 0 ] || die "no images in $ARCHIVE"
    exit $rc ;;
  --disc) [ $# -ge 2 ] || die "--disc needs a short name"; check_name "$2"; check_disc "$2" "${3:-}" ;;
  --file) [ $# -ge 2 ] || die "--file needs a path"; check_file "$2" ;;
  -*) die "unknown option $1 (see --help)" ;;
  *) check_name "$1"; check_image "$1" ;;
esac
