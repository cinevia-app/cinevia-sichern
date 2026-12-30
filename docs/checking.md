# Checking

A backup you have not checked is a hope. This chapter covers the three moments at which a copy is
checked: while reading the disc, after every copy of the image, and once a year for as long as you
keep it. It also covers burning an image back to a disc.

## While reading: is the copy complete?

**Blu-ray and 4K UHD.** The disc carries a table with a hash for every 96 sectors of its clips
(`AACS/ContentHash*.tbl`). MakeMKV checks every block it reads against that table. A clean run ends
without remark; otherwise the log ends with

```
Backup done but 2 files failed hash check
```

`rip.sh` stops there and leaves the backup folder in place. What to do:

1. Clean the disc and read it again under another short name (`the-matrix-2`). Read errors on
   optical discs move around: a second run often fails in different files or not at all.
2. If both runs have failures in different files, the two folders together hold every file intact
   once. `makemkv.log` of each run names the failed files; copy the good version of each into one
   folder and build the image from that with `image.sh`.
3. Files that fail in every run mark real damage. Try another drive before you give up on the disc.

A disc that reads slowly and noisily but passes the hash check is copied correctly.

**DVD.** DVDs have no hash table. `rip.sh` compares name and size of every file with the disc and
rejects a copy in which dvdbackup replaced unreadable blocks with zeros ([dvd.md](dvd.md)).

**The image.** `image.sh` compares every file inside the finished image with the backup folder
before it computes the checksum. From that moment the checksum stands for content that was verified
against the disc.

## The checksum

`image.sh` writes the SHA-256 of the image in two places:

- `archive/<short-name>/<short-name>.img.sha256`, in the format of `sha256sum`: 64 hexadecimal
  digits, two spaces, the file name;
- the column `sha256` of the inventory `existing.csv`.

The `.sha256` file travels with the image into the library. Cinevia reads it during a scan and
compares it with the inventory; a title whose file and inventory agree gains trust
([filing.md](filing.md)).

## After every copy

A copy is finished when the checksum at the destination matches, not when the copy command returns.
`file.sh` computes the SHA-256 again in the library, on the machine where the file now lies, and
only then marks the disc as filed. For copies you make by hand:

```sh
cd /srv/films/archive/the-matrix && sha256sum -c the-matrix.img.sha256      # Linux
cd /Volumes/Films/archive/the-matrix && shasum -a 256 -c the-matrix.img.sha256   # macOS
```

or, from anywhere: `tools/verify.sh --file /srv/films/archive/the-matrix/the-matrix.img`.

## Two copies

One disk fails without warning, and a RAID protects against a failing disk but not against deletion,
fire or theft. Keep every image twice, on storage that does not share a power supply, ideally not
a building: the library Cinevia plays from and one more disk. The working folder is not a copy; it is
where images are made and it gets emptied.

Space per disc: DVD 4 to 8 GB, Blu-ray 25 to 50 GB, 4K UHD 50 to 100 GB, HD DVD 15 to 30 GB. While you work on a disc,
the backup folder and the image exist side by side, so allow twice that in the working folder. Once
the image is built and verified, the folder `backup/` can go; the image contains everything in it.

## Once a year

Storage decays silently. A file that has not been read for years may no longer be readable when you
need it, and only reading it tells you.

```sh
tools/verify.sh --all                     # every image still in the working archive
tools/verify.sh the-matrix                # one image
```

For the library, run the check where the files are, so that the data does not travel over the network:

```sh
ssh pi@cinevia.local 'cd /srv/cinevia/films/archive && for d in */; do (cd "$d" && sha256sum -c --quiet *.sha256) || echo "FAILED: $d"; done'
```

Cinevia can do the reading for you: a scan "with checksums" (web interface, or the MCP tool
`scan_source` with `checksums`) computes the SHA-256 of every video and image file in a source,
throttled so that playback is not disturbed, and shows it per file. Compare with your inventory.

If a check fails: the file is damaged, not the checksum. Replace it from the second copy and
check the storage it was on (SMART values, file system).

Every check by `verify.sh` is appended to `check-log.csv` in the working folder (date, short name,
what was checked, result, time taken); the inventory keeps the date and result of the latest one.

## Burning an image to a disc (optional)

The images are the backup. A burned disc is an additional copy you can put into a player; it is
also the copy that ages fastest.

| Image | Blank disc |
|---|---|
| DVD up to 4.7 GB | DVD-R or DVD+R |
| DVD up to 8.5 GB | DVD+R DL |
| Blu-ray up to 25 GB | BD-R |
| Blu-ray up to 50 GB | BD-R DL |
| up to 100 GB | BD-R XL (three layers) |

The inventory's column `target_medium` names the one that fits. For BD-R, discs with an inorganic
recording layer ("HTL") keep longer than "LTH" discs. Many standalone players and game consoles play
burned BD-R and BD-R DL discs but not BD-R XL, the 100 GB M-Disc included; check your player's
documentation before buying XL discs for playback. For a burned Blu-ray that must play in a
standalone player, build the image on macOS (UDF 2.50, see [blu-ray.md](blu-ray.md)).

```sh
tools/burn.sh the-matrix
```

checks the image against its checksum, asks for the blank disc, burns with cdrecord at 4x (slowly
burned discs read better in other drives) and then reads the whole disc back and compares it with
the image's SHA-256. On Debian and Ubuntu, where cdrecord is not packaged, burn with growisofs and
run the read-back yourself:

```sh
growisofs -speed=4 -dvd-compat -Z /dev/sr0=archive/the-matrix/the-matrix.img
tools/verify.sh --disc the-matrix
```

## Checking burned discs

```sh
tools/verify.sh --disc the-matrix
```

reads every sector the image has from the disc in the drive, computes the SHA-256 and times each
megabyte. Results:

| Result | Meaning | Do |
|---|---|---|
| `ok` | identical, read at normal speed | nothing |
| `ok (n slow spot(s), watch)` | identical, but the drive needed retries in up to three places | check again next year |
| `ok, but n slow spots - burn again soon` | identical, four or more slow places | burn a new disc from the image |
| `READ ERROR at x GB` | a sector could not be read | burn a new disc |
| `MISMATCH` | the disc reads, but differs from the image | burn a new disc |

A slow spot is a megabyte that took more than two seconds: the drive had to retry. The data was
still correct, but the reserve of the disc's error correction is being used up there. That is why
checking once a year and burning again only when the result says so is enough; burning every disc
again on a schedule is not needed.

## Original discs that have become unreadable

Pressed discs fail too, some pressings after only a few years. The symptoms are the read errors
described above. Read a new disc soon after you buy it, while it is flawless; a backup made then
is the only complete one you will ever get from that disc.
