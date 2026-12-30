# Changelog

## [1.1.0] - 2026-12-30

- HD DVD: new chapter `docs/hd-dvd.md` and tool `hd-dvd.sh` (raw image of the disc, film as MKV). `rip.sh` recognises an HD DVD
  by itself, `file.sh` and `verify.sh` handle its two files.

## [1.0.0] - 2026-12-24

First release.

- Guide in nine chapters under `docs/`: drives, software, DVD, Blu-ray, 4K UHD, series, checking,
  filing, and the legal situation in Germany, Austria, Switzerland, the United States and the
  United Kingdom.
- Tools under `tools/` for macOS and Linux: `rip.sh`, `image.sh`, `verify.sh`, `file.sh`,
  `playlists.py`, `dvd-titles.py`, `remux.sh`, `burn.sh`, `inventory.py`.
- Tests that need no disc, and CI (shellcheck, Python compile, tests on Linux and macOS).
- `README.de.md`: German translation of the front page.

The tools are a first release and have not yet been run against a physical disc; the guide's commands are the ones used in practice. Reports welcome.
