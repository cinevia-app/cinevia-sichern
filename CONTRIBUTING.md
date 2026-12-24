# Contributing

Thank you! Corrections, additions and experience with particular drives and discs are very welcome,
and so are fixes to the tools.

Rules:

- **Never** add keys, key databases (e.g. `KEYDB.cfg`), drive firmware or anything that is not yours to share.
  Link to the source instead. Pull requests containing such files are closed and the files removed.
- No film content, excerpts, posters or screenshots of films.
- Legal statements need a source (law text, court decision, official guidance).
- Statements about drives, firmware and discs: say what you tested (drive model, firmware version, disc
  type, operating system) or link where it is documented.
- Sign off your commits (`git commit -s`, DCO). One topic per pull request; no mass-generated pull requests.

For the tools:

- Shell scripts pass `shellcheck -x tools/*.sh` and run with bash 3.2 (macOS) and current bash (Linux).
- Python uses the standard library only and runs with Python 3.8.
- Messages, comments and names are in English. No host names, addresses, user names or paths of your
  own setup; anything site-specific belongs in the configuration file.
- `python3 -m unittest discover -s tests` passes. A change to how playlists or titles are read comes with
  a test; the tests build their own tiny playlists, so no disc content is needed or wanted.

The guide is written in English; `README.de.md` is the German translation of the front page. If you
change `README.md`, change both.
