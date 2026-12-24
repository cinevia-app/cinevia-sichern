# 4K UHD

A 4K UHD disc is a Blu-ray with more layers, HEVC video and a stricter version of the same protection.
Read [blu-ray.md](blu-ray.md) first; this chapter covers what is different: the drive, the keys and
where they come from. The legal situation by country is in [legal.md](legal.md); whether you do this
is your decision.

## What is different

| | Blu-ray | 4K UHD |
|---|---|---|
| Layers and size | 1 or 2, up to 50 GB | 2 or 3, 50, 66 or 100 GB (BDXL) |
| Video | H.264, VC-1 or MPEG-2, 1080p | HEVC, 2160p, HDR10; optionally Dolby Vision, HDR10+ |
| `BDMV/index.bdmv` starts with | `INDX0200` | `INDX0300` |
| Protection | AACS 1, sometimes BD+ | AACS 2.0, on a few discs 2.1 |
| Drive | any Blu-ray drive | BDXL drive in LibreDrive mode |
| Region code | A, B, C | none |

**AACS 2** keeps the chain of keys from AACS 1 (Media Key Block, Volume ID, Volume Unique Key, unit
keys, see [blu-ray.md](blu-ray.md)) and closes the gaps that made AACS 1 easy to work around:

- The drive releases the Volume ID, and since bus encryption is mandatory any usable data at all, only
  after an authentication with AACS 2 host certificates. No such certificate and no AACS 2 device
  keys have become public. The open-source libaacs therefore cannot open a 4K UHD disc in a
  normal drive, whatever is in its key file.
- Licensed software players had to run inside a protected processor environment (Intel SGX), and
  the unit keys of some discs are not on the disc at all but fetched from a server on first
  playback.

What remains the same: one 16-byte value per pressing, the VUK (or the unit keys directly), opens
all clips of the disc. Two things are needed to make use of it: a drive that delivers the raw
sectors without the AACS 2 authentication, which is what **LibreDrive** does ([drives.md](drives.md)),
and the key for the disc.

## What you need

1. **A drive in LibreDrive mode.** Check: `makemkvcon info disc:0 | grep -i libredrive` must say
   `Using LibreDrive mode`. If not, [drives.md](drives.md).
2. **MakeMKV with a valid registration key.** The beta key from the forum thread
   [MakeMKV is free while in beta](https://forum.makemkv.com/forum/viewtopic.php?f=5&t=1053) or a
   purchased one; `makemkvcon reg <key>` ([software.md](software.md)).
3. **The key for your disc.** Three sources, described below. In most cases the first one does
   everything without your help.

## Where the key comes from

### 1. MakeMKV's own server

MakeMKV knows 4K UHD discs by a hash of their key files. When you open a disc, it looks in its local
cache and, if the disc is not there and internet access is enabled, asks its server. If the server
knows the disc, the key is stored locally, the disc opens and reading starts. From then on this
disc opens without network.

If the server does not know the disc yet, which happens with releases of the last few days and with
rare pressings, the log says that the disc's key is unknown and that a dump file was written to
MakeMKV's data folder (a `.tgz` file whose name starts with `MKB_`; the folder is listed in
[software.md](software.md)). The file contains the disc's AACS folder, no film content. The
[UHD FAQ in the forum](https://forum.makemkv.com/forum/viewtopic.php?f=16&t=16883) gives the address to
send it to; the key usually reaches the server within one or two days, and the disc opens after that.

### 2. KEYDB.cfg from the FindVUK database

Independent of MakeMKV there is a public collection of disc keys, the **FindVUK Online Database**:
<http://fvonline-db.bplaced.net/>. It offers one text file, `KEYDB.cfg` (packed as a zip, several
tens of megabytes unpacked), with one line per known disc, Blu-ray and 4K UHD. The
entries come from users of the Windows program FindVUK, which reads the key of a disc out of a
licensed software player while that plays the disc, and uploads it.

MakeMKV reads the file if it lies in its data folder under exactly this name:

| System | Path |
|---|---|
| macOS | `~/Library/MakeMKV/KEYDB.cfg` |
| Linux | `~/.MakeMKV/KEYDB.cfg` |
| Windows | `C:\Users\<name>\.MakeMKV\KEYDB.cfg` |

Restart MakeMKV after placing it. Keys from the file take effect when MakeMKV has none of its own for
the disc. Download the file again when a new disc is not in your copy; the database grows daily.

This repository does not contain the file or any part of it and will not accept it in contributions.

### 3. Looking up a single disc

To see whether a database has your disc, compute its **disc ID**: the SHA-1 of the file
`AACS/Unit_Key_RO.inf`. The AACS folder is not encrypted and can be read from the mounted disc
in any drive that mounts it:

```sh
shasum -a 1 /Volumes/<DISC>/AACS/Unit_Key_RO.inf                  # macOS
sha1sum /media/$USER/<DISC>/AACS/Unit_Key_RO.inf                 # Linux
```

If the system does not mount the disc, make an encrypted copy first (`makemkvcon backup disc:0 <folder>`,
without `--decrypt`) and take the file from that folder. The 40 hexadecimal digits are the disc ID.
Search for them, case-insensitively, in `KEYDB.cfg`:

```sh
grep -i 0A1B2C...  ~/Library/MakeMKV/KEYDB.cfg
```

A line has this form (fields separated by `|`, the letters say what follows):

```
0x<disc ID> = <title> (<volume label>) | D | <date> | M | 0x<media key> | I | 0x<volume ID> | V | 0x<VUK> | U | 1-0x<unit key> ... ; MKBv<NN>/FindVUK <x.y> - VolumeSize: <N> (BD)
```

| Field | Content |
|---|---|
| `D` | date on the disc |
| `M`, `I` | Media Key and Volume ID, if known |
| `V` | the Volume Unique Key |
| `U` | the unit keys, numbered; for 4K UHD discs often the only key given |

Not every field is present on every line. A line with `V` or `U` is enough to decrypt the disc.
What follows the `;` at the end of a line is a comment: the version of the disc's Media Key Block
(`MKBv`), the FindVUK version that read the key, and the size of the volume.

Above the disc lines the file has lines of another kind, which begin with `|`:

```
| DK | DEVICE_KEY ...
| PK | ...
```

These are device keys (`DK`) and processing keys (`PK`), the keys of players rather than of discs.
They belong to the file as it is distributed; for finding your disc only the line with its disc ID
matters.

## Making the copy

Exactly as for a Blu-ray:

```sh
tools/rip.sh dune-uhd "Dune (2021)"
```

`rip.sh` recognises the disc by `INDX0300` and enters "4K UHD" as the format. If MakeMKV produces
nothing and its log mentions LibreDrive or AACS 2, the script says so: the drive is not in LibreDrive mode.

What to expect:

- **Time and space.** 50 to 100 GB per disc, 45 minutes to two hours. Folder plus image need up to
  200 GB until you delete the folder.
- **Disconnects.** Three-layer discs make a USB drive work hardest. An abort after a minute or two
  with `OS error` is a power or drive problem, not a key problem: [drives.md](drives.md).
- **Hash check.** MakeMKV verifies every block against the disc's hash table, as for Blu-rays. This
  is the only cryptographic proof that the copy is complete; `rip.sh` refuses a backup with
  `failed hash check` ([checking.md](checking.md)).
- **Picture and sound are untouched.** The copy contains the HEVC video with its HDR10 metadata, a
  Dolby Vision enhancement layer where the disc has one (a second, small video stream in the same
  clip), HDR10+ data, Dolby Atmos and DTS:X exactly as pressed. Nothing is converted.
- **The image** is built like a Blu-ray image. A 100 GB image fits on a BD-R XL; many standalone
  players do not read burned BD-R XL discs, so for 4K UHD the image in your library is the copy you play.

To check a finished backup beyond the hash check:

```sh
head -c 8 archive/dune-uhd/backup/BDMV/index.bdmv                         # INDX0300
tools/playlists.py archive/dune-uhd/backup                                # the film, its tracks
ffmpeg -v error -playlist 800 -i bluray:archive/dune-uhd/backup -f null -   # decodes the whole film once
```

The last command takes about as long as the film at several times speed and prints nothing if
every frame decodes.

## AACS 2.1

A few discs, at first Japanese releases, use AACS 2.1. MakeMKV's log names the version when it
opens the disc. Whether a given disc is supported is answered fastest by searching the
[MakeMKV forum](https://forum.makemkv.com/forum/) for its title.

## An MKV for players

`remux.sh` copies a playlist into an MKV without re-encoding, including HDR10 metadata and Atmos.
Dolby Vision from discs is "profile 7" (base layer plus enhancement layer as two video streams). What
a stream copy with ffmpeg keeps of it depends on the ffmpeg version, and many players, Apple TV among
them, play profile 7 as plain HDR10. The image keeps everything; treat the MKV as a convenience copy
and check it with `ffprobe` on the player you use.
