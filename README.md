<div align="center">

<a href="https://cinevia-app.github.io"><img src="docs/bilder/logo.png" width="112" height="112" alt="Cinevia logo"></a>

# cinevia-sichern

**From the shelf to the archive.**<br>
How to back up the DVDs, Blu-rays, 4K UHD discs and HD DVDs you own, check them and file them for
[Cinevia](https://github.com/cinevia-app/cinevia).

[![Licence: Apache-2.0](https://img.shields.io/github/license/cinevia-app/cinevia-sichern?color=7d3cc8)](LICENSE)
[![CI](https://github.com/cinevia-app/cinevia-sichern/actions/workflows/ci.yml/badge.svg)](https://github.com/cinevia-app/cinevia-sichern/actions/workflows/ci.yml)
[![Part of Cinevia](https://img.shields.io/badge/part%20of-Cinevia-7d3cc8)](https://github.com/cinevia-app)

[Website](https://cinevia-app.github.io) ·
[Server](https://github.com/cinevia-app/cinevia) ·
[Apple apps](https://github.com/cinevia-app/cinevia-apple) ·
[Deutsch](README.de.md)

</div>

A guide and a set of small tools for making complete, verified copies of the discs on your own shelf
and filing them so that the [Cinevia server](https://github.com/cinevia-app/cinevia) reads them:
one image per disc (an MKV for an HD DVD), bit for bit what the disc contains, playable on Apple TV, iPhone, iPad and Mac
with all audio tracks, subtitles and chapters.

## The way of a disc

```sh
tools/rip.sh the-matrix "The Matrix (1999)"     # read the disc decrypted, build the image, store its SHA-256
tools/verify.sh the-matrix                       # check the image against the checksum
tools/file.sh the-matrix                         # copy it to your library, check it again there
```

Then the disc goes back on the shelf, and the film appears in Cinevia under its title.
A DVD takes 15 to 30 minutes, a Blu-ray 30 to 90, a 4K UHD disc up to two hours, an HD DVD about an hour.

## The guide

| Chapter | What it answers |
|---|---|
| [Drives](docs/drives.md) | Which drive reads what; LibreDrive and firmware for 4K UHD; enclosures and power; USB drives that drop out |
| [Software](docs/software.md) | MakeMKV, libdvdcss, dvdbackup, mkisofs, ffmpeg: where from, how to install on macOS and Linux; the MakeMKV key |
| [DVD](docs/dvd.md) | CSS and how libdvdcss gets the keys; region codes; structural protection; read errors; decoy titles |
| [Blu-ray](docs/blu-ray.md) | AACS and BD+ step by step; how MakeMKV decrypts; building a UDF 2.50 image; finding the film among the playlists |
| [4K UHD](docs/4k-uhd.md) | AACS 2; where disc keys come from (MakeMKV, KEYDB.cfg from FindVUK); the disc ID; what to expect |
| [HD DVD](docs/hd-dvd.md) | The Xbox 360 drive; combo discs and the right side; raw image and MKV; the name Cinevia needs |
| [Series](docs/series.md) | Episode order: the play-all playlist, Sony's playbackconfig.xml, menu pictures; bonus discs |
| [Checking](docs/checking.md) | Hash check while reading; SHA-256 after every copy; the yearly check; burning to BD-R and checking burned discs |
| [Filing](docs/filing.md) | Folders and names exactly as Cinevia reads them; the inventory `existing.csv`; uploading to the server |
| [Legal](docs/legal.md) | Private copy and circumvention in Germany, Austria, Switzerland, the United States and the United Kingdom |

## The tools

In [`tools/`](tools/README.md), for macOS and Linux. Shell and Python without third-party packages;
every tool explains itself with `--help`.

> The tools are a first release and have not yet been run against a physical disc (`hd-dvd.sh`: only against the raw image of one); the guide's commands are the ones used in practice. Reports welcome.

| Tool | Does |
|---|---|
| `rip.sh` | reads a DVD (dvdbackup, libdvdcss) or a Blu-ray / 4K UHD disc (MakeMKV) into a decrypted folder and judges the result; hands an HD DVD to `hd-dvd.sh` |
| `hd-dvd.sh` | reads an HD DVD: raw image of the disc, and from it the film as MKV |
| `image.sh` | builds the image from the folder, compares it with the folder, stores the SHA-256 |
| `verify.sh` | checks images, burned discs or any file against the stored checksum; keeps a log |
| `file.sh` | copies an image to the library (local or over ssh) in the layout Cinevia reads, verifies it there |
| `playlists.py` | lists Blu-ray playlists, marks loops, play-all lists and copies, finds the episodes of a series disc |
| `dvd-titles.py` | lists DVD title sets and points out decoy titles |
| `remux.sh` | writes one playlist as an MKV without re-encoding |
| `burn.sh` | burns an image and reads the disc back |
| `inventory.py` | reads and writes the inventory `existing.csv` |

You bring the programs that do the reading (MakeMKV, libdvdcss and the others in
[Software](docs/software.md)); nothing of them is in this repository.

## Principles

- Describes how **you** back up **your own** discs. The legal situation is stated factually per country;
  whether you do it is your decision.
- **No keys, key databases or firmware files in this repository**, only links to their sources.
- **No film content**, no excerpts, no posters.
- Great films deserve to be bought.

## Contributing

Corrections and experience reports are welcome: [CONTRIBUTING.md](CONTRIBUTING.md). Please keep to the
principles above; pull requests with keys, firmware or film content are closed.

## Licence

[Apache License 2.0](LICENSE). Made by Jürgen Koller Software GmbH, imprint: <https://juergenkoller.software>.

---

## Deutsch

Vom Regal ins Archiv: Anleitung und Werkzeuge, um eigene DVDs, Blu-rays, 4K-UHD-Discs und HD DVDs zu
sichern, zu prüfen und für Cinevia abzulegen. Die deutsche Fassung dieser Seite steht in
[README.de.md](README.de.md); die Kapitel unter `docs/` und die Werkzeuge sind englisch.
