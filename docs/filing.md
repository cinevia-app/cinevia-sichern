# Filing

Where the finished images go and what they are called, so that [Cinevia](https://github.com/cinevia-app/cinevia)
finds them, names them correctly and splits series discs into episodes. Everything here follows what
the Cinevia server (version 2.0) actually reads.

## What Cinevia reads

A Cinevia **source** is a folder; the server scans it with all subfolders. It takes

- **disc images**: `.iso`, `.img`, `.udf`, with a Blu-ray (`BDMV`) or DVD (`VIDEO_TS`) structure inside.
  It reads UDF and ISO 9660 itself, without mounting; the images `image.sh` builds are of this kind;
- **video files**: `.mkv`, `.mp4`, `.m4v`, `.mov`, `.m2ts`, `.ts` and a few older formats.

It does not treat an unpacked `BDMV` or `VIDEO_TS` folder as a disc; the clips in it would show up as
loose video files. **File the image, not the backup folder.** For a Blu-ray image the server plays the main playlist, for a DVD image the main title
([blu-ray.md](blu-ray.md), [dvd.md](dvd.md)).

Next to each file the server later writes a small file `<name>.cinevia.json` with what it knows about
the title. Leave these in place; they let a rebuilt catalog recover your corrections. The server
needs write permission in the folder for that, and read permission on the files (user `cinevia`
on a standard installation; `image.sh` makes images readable for everyone on the machine).

An **HD DVD** is filed as MKV, not as image, and its file name has to end in `HD DVD`
(`Miami Vice (2006) HD DVD.mkv`): that is how the server (2.1 or newer) tells it from a Blu-ray. See [hd-dvd.md](hd-dvd.md).

## Two layouts

Set `LIBRARY` to the folder (or `host:/path`) and choose with `LAYOUT`. `file.sh` does the rest.

### archive (default): short names, titles from the inventory

```
<LIBRARY>/
  existing.csv
  archive/
    the-matrix/
      the-matrix.img
      the-matrix.img.sha256
    the-x-files-s01-d1/
      the-x-files-s01-d1.img
      the-x-files-s01-d1.img.sha256
```

File names never change, whatever you later decide a title should be. The titles come from
**`existing.csv`**, the inventory the tools keep. The server looks for a file of that name in the
source folder and in the folder above it, so both `<LIBRARY>` and `<LIBRARY>/archive` work as the
source. It is a semicolon-separated text file whose first line names the columns:

```
short_name;title;format;backed_up_on;image_gb;image_sectors;target_medium;sha256;...
the-matrix;The Matrix (1999);Blu-ray;2026-12-01;31.52;15390720;BD-R DL 50 GB;5f0c...
the-x-files-s01-d1;The X-Files S01E01-E04;DVD;2026-12-02;7.61;3716608;DVD+R DL 8.5 GB;a91e...
```

The server uses `short_name`, `title` and, if present, `format` and `sha256`; other columns are
ignored. It finds the line for an image by the file's name without extension, or by the name of the
folder the image is in. The `title` is read like a file name (next section). If the image has a
`.sha256` file next to it, its checksum is compared with the `sha256` column; a match counts as
evidence that the file is the one the inventory describes.

A title that comes from the inventory starts as a **suggestion** in Cinevia: shown under that name
and open to correction. This is the layout to prefer.

### title: the file name is the title

```
<LIBRARY>/
  The Matrix (1999).iso
  The Matrix (1999).iso.sha256
  The X-Files S01E01-E04.iso
  The X-Files S01E01-E04.iso.sha256
```

No inventory is needed in the library; any other program sees sensible names too. The characters
`' : / \ " * ? < > |` are removed from the title for the file name. A title from the file name
alone carries less weight in Cinevia than one from the inventory and starts as **open** until a
lookup or you confirm it.

Do not use both layouts for the same disc in one source.

## How names are read

The same rules apply to the `title` column and to file names.

| Name | Read as |
|---|---|
| `The Matrix (1999)` | film "The Matrix", year 1999 |
| `Blade Runner (1982) Final Cut`, `Dune (2021) - HDR10` | film and year; what follows the year is dropped |
| `Mr. Nobody (2009)` | dots inside a title are kept |
| `The.Matrix.(1999)` | dots as spaces, if the name has no spaces |
| `the-matrix`, `the_matrix` | short name (lowercase, hyphens or underscores): "The Matrix"; for a short name, the disc's own title wins if it has one |
| `Amélie (2001) {tmdb-194}` | film, year and the TMDB id: no guessing at all |
| `Show S01E05` | series "Show", season 1, episode 5 |
| `Show S01E01-E04`, `Show S01E01 - E04`, `Show S01E01E02` | episodes 1 to 4 (1 to 2) on one disc or in one file |
| `Show 1x05`, `Show S1E5`, `show-s01e01-e04` | the same in other spellings |
| `Show S03` | season 3, no episode numbers: stays one title |
| `Show (2004) S01E01` | series with a year in its name |

The year in parentheses matters. With it, a lookup finds the right film among remakes and namesakes;
without it, Cinevia has to guess. Use the year of first release.

An image whose title names a range of episodes is split into one episode per piece of the disc
when the count fits; the rule and how to check it beforehand are in [series.md](series.md).

Besides the name, the server looks at the disc itself: the title in `BDMV/META/DL/bdmt_*.xml`, the
volume label and the running time. These confirm or contradict the name; they do not replace it,
except for short names.

## Filing

```sh
tools/file.sh the-matrix
```

copies the image and its `.sha256` file to the library with rsync, computes the SHA-256 again there,
compares it, notes `filed_on` in the inventory and, in the archive layout, updates `existing.csv` in
the library. An interrupted transfer continues when you run the command again. Over a 100 Mbit/s
link a 50 GB Blu-ray takes about 75 minutes, over gigabit about ten.

With `LIBRARY="pi@cinevia.local:/srv/cinevia/films"` the copy goes over ssh; set up key
authentication first (`ssh-copy-id pi@cinevia.local`), since the tool does not ask for passwords.
The account needs write access to the folder, and the server's user read access to what arrives
there.

By hand, the same thing:

```sh
rsync -a --partial --progress archive/the-matrix/the-matrix.img archive/the-matrix/the-matrix.img.sha256 \
      pi@cinevia.local:/srv/cinevia/films/archive/the-matrix/
ssh pi@cinevia.local 'cd /srv/cinevia/films/archive/the-matrix && sha256sum -c the-matrix.img.sha256'
rsync -a existing.csv pi@cinevia.local:/srv/cinevia/films/
```

## In Cinevia

1. Once: add the library folder as a source (web interface, `https://<host>.local:8443/web/`), as
   described in [Installing Cinevia](https://github.com/cinevia-app/cinevia/blob/main/docs/installation.md).
2. New files in a source on a local disk are noticed by themselves once they have stopped growing.
   On network drives, or to have it at once, start a scan of the source.
3. New titles appear with the name from the inventory or the file. Titles the server is unsure
   about are collected for review; confirm or correct them there. A confirmed title is locked against
   later guesses.

Moving or renaming a file later is fine: the server recognises it by size and content and keeps the
title, its progress and your corrections.

## After filing

When an image is filed and verified, and exists on a second disk ([checking.md](checking.md)), the
copy in the working folder can go:

```sh
rm -r archive/the-matrix/backup archive/the-matrix/the-matrix.img
```

Keep the small files (`makemkv.log`, `the-matrix.img.sha256`) and the inventory. They are the record
of how and when the copy was made, and `existing.csv` is the list of everything you have.
