# Tools

> The tools are a first release and have not yet been run against a physical disc (`hd-dvd.sh`: only against the raw image of one); the guide's commands are the ones used in practice. Reports welcome.

Small programs for the steps the [guide](../README.md#the-guide) describes. Shell (bash 3.2 or newer)
and Python 3.8 or newer without third-party packages; macOS and Linux. Every tool prints its
description with `--help`.

## Setting up

1. Install the programs the tools call: [docs/software.md](../docs/software.md).
2. Copy [`config.example`](config.example) to `~/.config/cinevia-sichern/config` and set at least
   `WORK_DIR` (where you work) and `LIBRARY` (where Cinevia reads). Every setting can also be given
   in the environment for a single run: `LIBRARY=/Volumes/Films tools/file.sh the-matrix`.
3. Run the tools from anywhere; they find each other.

## What ends up where

```
<WORK_DIR>/
  existing.csv                      the inventory: one line per disc
  check-log.csv                     every check verify.sh has made
  archive/
    the-matrix/
      backup/                       the decrypted copy of the disc (BDMV/... or VIDEO_TS/...)
      the-matrix.img                the image
      the-matrix.img.sha256         its SHA-256
      makemkv.log                   what MakeMKV said (dvdbackup.log for a DVD)
```

For an HD DVD the folder holds `<Title (Year)> HD DVD.mkv` and the encrypted raw image `<short-name>.img`, each with its
`.sha256`, and no `backup/`.

The **short name** (`the-matrix`: lowercase letters, digits, hyphens) names the folder, the image and
the line in the inventory. The **title** (`The Matrix (1999)`) is what Cinevia shows; you give it to
`rip.sh` once, and it lives in the inventory from then on.

## The tools

| Tool | Usage | Chapter |
|---|---|---|
| `rip.sh` | `rip.sh [--no-image] [--keep-disc] <short-name> ["Title (Year)"]` | [DVD](../docs/dvd.md), [Blu-ray](../docs/blu-ray.md), [4K UHD](../docs/4k-uhd.md) |
| `hd-dvd.sh` | `hd-dvd.sh [--keep-disc] <short-name> ["Title (Year)"]` | [HD DVD](../docs/hd-dvd.md) |
| `image.sh` | `image.sh <short-name> [VOLUME_LABEL]` | [Blu-ray](../docs/blu-ray.md), [Checking](../docs/checking.md) |
| `verify.sh` | `verify.sh <short-name>` · `--all` · `--disc <short-name> [device]` · `--file <path>` | [Checking](../docs/checking.md) |
| `file.sh` | `file.sh <short-name>` | [Filing](../docs/filing.md) |
| `playlists.py` | `playlists.py <folder> [--all] [--playlist N] [--episodes COUNT] [--json]` | [Blu-ray](../docs/blu-ray.md), [Series](../docs/series.md) |
| `dvd-titles.py` | `dvd-titles.py [--list] <folder or image> ...` | [DVD](../docs/dvd.md) |
| `remux.sh` | `remux.sh [--playlist N] [--title "Name"] [--to-library] <short-name>` | [Series](../docs/series.md) |
| `burn.sh` | `burn.sh <short-name>` | [Checking](../docs/checking.md) |
| `inventory.py` | `inventory.py --file existing.csv get\|set\|list ...` | [Filing](../docs/filing.md) |

`common.sh` holds the settings and helpers the shell tools share; it is not run by itself.

## What the tools never do

- They contain no keys and no decryption code. Decrypting is done by the programs you install
  (MakeMKV, libdvdcss).
- They never overwrite a backup folder or an image that exists; remove it yourself if you want to
  start over.
- They delete nothing in your archive or library, with one exception you ask for:
  `remux.sh --to-library` removes the local MKV after its copy in the library has the same size.
- They do not use `sudo`.

## Tests

```sh
python3 -m unittest discover -s tests -v
shellcheck -x tools/*.sh
```

The tests need no drive and no disc. They synthesize playlists and DVD title sets, and on a system
that can build images (macOS, or Linux with mkisofs or genisoimage) they run `image.sh`, `verify.sh`
and `file.sh` on a made-up Blu-ray folder of a few kilobytes.
