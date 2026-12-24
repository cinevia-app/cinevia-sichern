# DVD

How a DVD-Video is protected, how the copy is made and decrypted, and what to check afterwards.
The legal situation by country is in [legal.md](legal.md); whether you do this is your decision.

## What is on the disc

A DVD-Video keeps everything in the folder `VIDEO_TS`:

| File | Content |
|---|---|
| `VIDEO_TS.IFO`, `VIDEO_TS.VOB` | the disc's table of contents and its first menu |
| `VTS_01_0.IFO` | title set 1: its titles, chapters, audio and subtitle tracks |
| `VTS_01_0.VOB` | menus of title set 1 |
| `VTS_01_1.VOB`, `VTS_01_2.VOB` ... | the video of title set 1, in pieces of up to 1 GB |
| `*.BUP` | backup copies of the IFO files |

A film is one title in one title set; episodes of a series are several titles or several title sets.
Some discs also carry a `AUDIO_TS` folder (empty) and files for computers next to it.

## The protection

**CSS** (Content Scramble System) encrypts the VOB files, sector by sector, with a 40-bit key per
title set. The title keys are stored on the disc, encrypted with a disc key, which in turn is stored
encrypted in an area a drive only releases after an authentication exchange with the player.

**libdvdcss** gets the title keys in one of three ways, and tries them in this order:

1. It performs the authentication with the drive, reads the encrypted disc key and decrypts it with
   one of the player keys it knows.
2. If no player key fits, it computes the disc key from its encrypted form directly; the 40-bit
   cipher allows that in seconds.
3. If the drive refuses the exchange (see region code below), it works out each title key from the
   encrypted video itself: MPEG data has predictable byte patterns, and a few encrypted sectors
   are enough. Because this needs no cooperation from the drive, it also works on an image file.

Keys it has found are cached in `~/.dvdcss/`, one folder per disc.

**Region code.** The disc names the regions it may be played in (1 to 8). Drives since 2000 (RPC-2)
store one region themselves, changeable five times, and refuse the authentication for discs of
another region. libdvdcss then falls back to method 3. A drive that has never had a region set
refuses every disc; set it once (on macOS the system asks on the first DVD, on Linux `regionset`).

**Structural protection.** Many DVDs from 2005 on add deliberately unreadable sectors, title sets
that point to rubbish, or dozens of fake titles, sold under names such as ARccOS or RipGuard. A
player follows the disc's navigation and never touches these areas; a program that copies sector
by sector runs into them. dvdbackup reads file by file from the table of contents, which
avoids most of them, and fills blocks it cannot read with zeros.

**Analogue protection** (Macrovision) affects only the analogue video output of a player. It is a
flag in the files and has no effect on a copy.

## Making the copy

Insert the disc, wait until the system has mounted it, then:

```sh
tools/rip.sh memento "Memento (2000)"
```

What happens, step by step, and how to do each step by hand:

1. **Mirror `VIDEO_TS` decrypted.** dvdbackup opens the disc through libdvdread, which uses
   libdvdcss for every VOB sector:

   ```sh
   dvdbackup -M -p -i /Volumes/MEMENTO -o archive/memento -n backup      # macOS: the mount point
   dvdbackup -M -p -i /dev/sr0 -o archive/memento -n backup              # Linux: the device
   ```

   `-M` mirrors the whole disc, `-p` shows progress. If libdvdcss is missing, dvdbackup copies the
   files still encrypted and says "libdvdread: Encrypted DVD support unavailable" at the start.
2. **Copy everything outside `VIDEO_TS`** unchanged (the part of the disc meant for computers).
3. **Compare** name and size of every file with the disc. dvdbackup leaves out empty placeholder
   files; they are added so that the copy matches 1:1.
4. **Reject padding.** If dvdbackup filled unreadable blocks with zeros, its log has lines starting
   with `padding`. The sizes are right even then, so only the log shows it. `rip.sh` stops; the
   backup folder stays for you to inspect.
5. **Build the image** with `image.sh`:

   ```sh
   mkisofs -dvd-video -udf -D -V MEMENTO -o archive/memento/memento.img archive/memento/backup
   ```

   `-dvd-video` lays the files out in the order and alignment the DVD-Video standard requires,
   `-udf` adds the UDF 1.02 file system next to ISO 9660; the result is what a pressed DVD
   contains, minus the encryption. The image is mounted and compared with the folder, then its
   SHA-256 is stored.

The image plays in any software player, can be burned to a DVD±R (single layer up to 4.7 GB, double
layer up to 8.5 GB; the inventory says which one fits) and is what Cinevia reads.

## Read errors

A message about padding, or an abort by dvdbackup, means the drive could not read part of the disc.

- Clean the disc (from the centre outwards, not in circles) and read again.
- Try another drive. Drives differ a lot in how well they read damaged or badly pressed discs.
- If the unreadable part belongs to a structural protection, it lies outside the film. Look at the
  log: padding in a title set that `dvd-titles.py` shows as a few seconds long or implausibly
  large is not a loss, padding in the main title set is.

A copy with gaps in the film plays with frozen or blocky picture for the length of the gap: 4 MB are
roughly four seconds.

## Decoy titles

Players, and Cinevia, take the longest title of a DVD for the film. On discs with fake titles the
longest title can be a decoy: it claims a running time of two hours but holds a few megabytes, or it
strings the film's cells together in the wrong order. Check a backup folder or an image:

```sh
tools/dvd-titles.py --list archive/memento/backup
tools/dvd-titles.py /srv/films/*.iso
```

`ok` means the longest title set is also the one with the most data. `DECOY`, `SUSPICIOUS` and
`SAME LENGTH` name the title sets to look at. On the server, `cinevia-server disc-image <file>` lists all
titles of an image with their running times.

## Series on DVD

Several episodes on one DVD are several titles. File the image under a name with the episode range
(`Show S01E01-E04`); Cinevia splits it into episodes ([series.md](series.md), [filing.md](filing.md)).
