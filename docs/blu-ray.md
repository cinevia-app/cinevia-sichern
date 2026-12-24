# Blu-ray

How a Blu-ray is protected, how the decrypted copy is made, and how to find the film among the
playlists. 4K UHD discs build on this chapter; what differs is in [4k-uhd.md](4k-uhd.md).
The legal situation by country is in [legal.md](legal.md); whether you do this is your decision.

## What is on the disc

```
BDMV/
  index.bdmv            what starts when the disc is inserted; "INDX0200" (Blu-ray) or "INDX0300" (4K UHD)
  MovieObject.bdmv      navigation commands
  PLAYLIST/00800.mpls   playlists: which clips, from where to where, in which order; tracks; chapters
  CLIPINF/00800.clpi    per clip: streams, timing
  STREAM/00800.m2ts     the clips: video, audio, subtitles as an MPEG transport stream
  BDJO/, JAR/           Java menus and applications (BD-J)
  META/DL/bdmt_eng.xml  disc title and thumbnail, per language
CERTIFICATE/            signatures for BD-J
AACS/                   everything AACS needs: key blocks, encrypted keys, hash tables
BDSVM/                  only on discs with BD+: the program for its virtual machine
```

The film is not a file but a **playlist**: `00800.mpls` may name one clip or a hundred. A disc has
between a handful and several hundred playlists, for the film, each extra, each menu loop, sometimes
each language version.

## The protection

### AACS

AACS encrypts the clips (`STREAM/*.m2ts`) with AES-128. The chain of keys:

1. `AACS/MKB_RO.inf` is the **Media Key Block**. A licensed player holds device keys; applied to
   the block they yield the **Media Key**. The licensing body issues a new block version every few
   months (v1 in 2006, past v80 by now) in which known, leaked device keys no longer work.
2. The disc carries a **Volume ID** in an area that is not part of the file system. A drive releases
   it only to a host that proves, with a certificate, that it is a licensed player. Block versions
   also revoke host certificates, and a drive remembers the newest revocation list it has seen.
3. Media Key and Volume ID together give the **Volume Unique Key (VUK)**: one AES operation
   (AES-G) on the two values.
4. `AACS/Unit_Key_RO.inf` holds the **unit keys** (title keys), encrypted with the VUK. A disc
   usually has one.
5. Each clip is divided into units of 6144 bytes. The first 16 bytes of a unit stay in the clear and,
   with the unit key, give the key for the rest of the unit (AES-128-CBC).

So one value opens the whole disc: the VUK. It is 16 bytes, it is the same for every copy of a
pressing, and anyone who has it needs neither device keys nor a certificate nor the Volume ID.
Databases of VUKs are indexed by the **disc ID**, the SHA-1 of `AACS/Unit_Key_RO.inf`
([4k-uhd.md](4k-uhd.md) shows how to compute it).

Some discs additionally set the **bus encryption** flag: the drive then encrypts the sectors on their way to the
computer with a key from the authentication. A program that authenticates removes it in passing.

`AACS/ContentHash000.tbl` (one per layer) lists a hash for every 96 sectors of the clips. It
exists so that players can detect altered discs; for a backup it is the proof that every block
arrived intact.

### BD+

A minority of discs, most of them from 20th Century Fox, add BD+. Parts of the clips
are deliberately damaged on the disc. `BDSVM/00000.svm` contains a program for a small virtual
machine that every player must run; it produces a table of repairs that the player applies while
playing. Removing BD+ means running that program (or an equivalent) once and writing the repaired
clips.

### What is not copy protection

**Cinavia** is an inaudible watermark in the audio of some films. Certain licensed players stop or
mute when they find it in a file that is not on an original disc. It is part of the sound and is
copied with it; software players and Cinevia do not look for it. **Region codes** A, B, C are
checked by the player's software, not enforced by drive or encryption; a copy has no region.

## How MakeMKV decrypts

MakeMKV brings its own means for every step of the chain and updates them over the internet:

- For discs up to the Media Key Block version it has keys for, it computes the VUK itself and needs
  no network.
- For newer discs it asks its server for the key of this disc ID. The answer is cached on your
  machine; from then on the disc opens offline.
- It also reads `KEYDB.cfg`, a text file of VUKs, from its data folder if you put one there.
- In LibreDrive mode ([drives.md](drives.md)) it does not depend on the drive's authentication and
  revocation state at all. For Blu-rays, unlike 4K UHD, LibreDrive is helpful but not required.
- BD+ is removed while reading.

`makemkvcon backup --decrypt disc:0 <folder>` writes the disc's files to the folder, same names and
structure, clips decrypted. While reading it checks every block against the content hash table and
at the end reports either nothing or `Backup done but N files failed hash check`.

Without `--decrypt` the same command writes a 1:1 copy that is still encrypted, including the `AACS`
folder. That is useful when a disc is too new for any key yet: read it now while it is flawless,
decrypt the folder later with MakeMKV's "open files" function.

**The open-source way.** [libaacs](https://www.videolan.org/developers/libaacs.html) implements the
chain above for players like VLC and mpv. It has no keys of its own and reads them from
`KEYDB.cfg` (`~/.config/aacs/KEYDB.cfg`, on macOS `~/Library/Preferences/aacs/KEYDB.cfg`):
either a VUK for the disc ID, or device keys and a host certificate old enough for the disc's and the
drive's revocation state. [libbdplus](https://www.videolan.org/developers/libbdplus.html) does the
same for BD+. With a VUK in the file, the players open the disc directly; there is no ready
open-source program that writes a complete decrypted backup as MakeMKV does.

## Making the copy

```sh
tools/rip.sh the-matrix "The Matrix (1999)"
```

1. **Read and decrypt** with the MakeMKV command above into `archive/the-matrix/backup`. The whole
   output goes to `makemkv.log` next to it.
2. **Judge the log.** `rip.sh` stops if MakeMKV reported `failed hash check` (parts of the disc
   were not read correctly, see [checking.md](checking.md)), or `OS error` / `Failed to save` (the
   drive dropped out, see [drives.md](drives.md)), or left no `BDMV/index.bdmv`.
3. **Eject**, then **build the image** (`image.sh`). On macOS that is a UDF 2.50 file system, the
   one real Blu-rays use, created with the system's own `newfs_udf` and filled with the files:
   folders and small files first, the big clips last. The folders `AACS` and `MAKEMKV` are left out.
   The image is as large as the content plus a small reserve, at most the size of the blank disc
   it fits on (25, 50 or 100 GB). On Linux the image is a UDF 1.02 + ISO 9660 file system made by
   mkisofs or genisoimage; Cinevia and software players read both kinds.
4. **Compare** every file in the image with the backup folder, then compute the **SHA-256** and
   store it next to the image and in the inventory.

A 50 GB Blu-ray takes 30 to 90 minutes to read. Folder and image together need twice the disc's size
until you delete the folder; the image contains everything.

## Finding the film: playlists

```sh
tools/playlists.py archive/the-matrix/backup
```

lists the playlists, largest first, with running time, size, number of tracks and chapters, and notes:

| Note | Meaning |
|---|---|
| `loop` | one short clip repeated hundreds of times. Runs longer than the film, on purpose: a program that simply takes the longest playlist gets the wrong one. The column "unique" shows the running time without repetition. |
| `play-all` | plays clips one after another that are also playlists of their own: all episodes, all extras |
| `copy of N` | identical content under a second number |

The film is normally the playlist that covers the most data, has the most audio and subtitle tracks
and has chapters. Three situations need a look:

- **Language versions.** Some discs (Disney among them) contain the film several times, for example as
  playlists 800, 801 and 802: same length, same clips, except for the first clip, which carries
  the title and opening text in English, German or another language. The tool prints "Same length"
  in that case. To tell them apart, look at a frame from the first clip of each
  (`playlists.py <folder> --playlist 801` names the clips):

  ```sh
  ffmpeg -ss 20 -i archive/<name>/backup/BDMV/STREAM/00801.m2ts -frames:v 1 801.png
  ```

- **Versions of the film.** Theatrical and extended cut share most clips and differ in length. Both
  are legitimate playlists; the longer one is not automatically "the" film.
- **Obfuscation.** A few publishers ship hundreds of playlists of equal length that play the same
  clips in different orders; only one order is right. The disc's own navigation knows which. If
  the candidates all look alike in the table, MakeMKV's title list for the disc usually marks the
  right one, and the MakeMKV forum has a thread for most such discs.

Cinevia chooses the main playlist of an image by rules close to the ones above (repetition last,
then collections, then tracks and length) and plays it.
`cinevia-server disc-image <file>` shows its view of an image.

## An MKV instead of the image

Cinevia plays the image. For players that only take files, `remux.sh` writes a playlist as MKV
without re-encoding: every track is copied bit for bit, languages and chapters come from the
playlist.

```sh
tools/remux.sh --playlist 801 star-wars-7
```
