<div align="center">

<a href="https://cinevia-app.github.io"><img src="docs/bilder/logo.png" width="112" height="112" alt="Cinevia logo"></a>

# cinevia-sichern

**Vom Regal ins Archiv.**<br>
Eigene DVDs, Blu-rays, 4K-UHD-Discs und HD DVDs sichern, prüfen und für
[Cinevia](https://github.com/cinevia-app/cinevia) ablegen.

[![Licence: Apache-2.0](https://img.shields.io/github/license/cinevia-app/cinevia-sichern?color=7d3cc8)](LICENSE)
[![CI](https://github.com/cinevia-app/cinevia-sichern/actions/workflows/ci.yml/badge.svg)](https://github.com/cinevia-app/cinevia-sichern/actions/workflows/ci.yml)
[![Part of Cinevia](https://img.shields.io/badge/part%20of-Cinevia-7d3cc8)](https://github.com/cinevia-app)

[Website](https://cinevia-app.github.io) ·
[Server](https://github.com/cinevia-app/cinevia) ·
[Apple apps](https://github.com/cinevia-app/cinevia-apple) ·
[English](README.md)

</div>

Eine Anleitung und ein Satz kleiner Werkzeuge, um vollständige, geprüfte Kopien der Discs im eigenen
Regal anzulegen und so abzulegen, dass der [Cinevia-Server](https://github.com/cinevia-app/cinevia) sie
liest: ein Abbild je Disc (bei HD DVDs eine MKV), Bit für Bit der Inhalt der Disc, abspielbar auf Apple TV, iPhone, iPad und
Mac mit allen Tonspuren, Untertiteln und Kapiteln.

Die Kapitel unter `docs/`, die Werkzeuge und ihre Meldungen sind englisch; diese Seite ist die
Übersetzung der [englischen Startseite](README.md).

## Der Weg einer Disc

```sh
tools/rip.sh the-matrix "The Matrix (1999)"     # Disc entschlüsselt einlesen, Abbild bauen, SHA-256 ablegen
tools/verify.sh the-matrix                       # Abbild gegen die Prüfsumme prüfen
tools/file.sh the-matrix                         # in die Mediathek kopieren und dort erneut prüfen
```

Danach kommt die Disc zurück ins Regal, und der Film erscheint in Cinevia unter seinem Titel.
Eine DVD braucht 15 bis 30 Minuten, eine Blu-ray 30 bis 90, eine 4K-UHD-Disc bis zu zwei Stunden, eine HD DVD etwa eine Stunde.

## Die Anleitung

| Kapitel | Was es beantwortet |
|---|---|
| [Laufwerke](docs/drives.md) | Welches Laufwerk was liest; LibreDrive und Firmware für 4K UHD; Gehäuse und Stromversorgung; USB-Laufwerke, die sich abmelden |
| [Software](docs/software.md) | MakeMKV, libdvdcss, dvdbackup, mkisofs, ffmpeg: woher, Installation unter macOS und Linux; der MakeMKV-Schlüssel |
| [DVD](docs/dvd.md) | CSS und wie libdvdcss an die Schlüssel kommt; Regionalcodes; Strukturschutz; Lesefehler; Lockvogel-Titel |
| [Blu-ray](docs/blu-ray.md) | AACS und BD+ Schritt für Schritt; wie MakeMKV entschlüsselt; ein UDF-2.50-Abbild bauen; den Film unter den Playlists finden |
| [4K UHD](docs/4k-uhd.md) | AACS 2; woher die Disc-Schlüssel kommen (MakeMKV, KEYDB.cfg von FindVUK); die Disc-ID; womit zu rechnen ist |
| [HD DVD](docs/hd-dvd.md) | Das Laufwerk der Xbox 360; Kombi-Discs und die richtige Seite; Rohabbild und MKV; der Name, den Cinevia braucht |
| [Serien](docs/series.md) | Folgenreihenfolge: die Gesamtwiedergabe-Playlist, Sonys playbackconfig.xml, Menübilder; Bonus-Discs |
| [Prüfen](docs/checking.md) | Hash-Prüfung beim Lesen; SHA-256 nach jeder Kopie; die jährliche Prüfung; Brennen auf BD-R und Prüfen gebrannter Discs |
| [Ablegen](docs/filing.md) | Ordner und Namen genau so, wie Cinevia sie liest; die Bestandsliste `existing.csv`; Hochladen auf den Server |
| [Recht](docs/legal.md) | Privatkopie und Umgehung in Deutschland, Österreich, der Schweiz, den USA und dem Vereinigten Königreich |

## Die Werkzeuge

In [`tools/`](tools/README.md), für macOS und Linux. Shell und Python ohne Fremdpakete; jedes Werkzeug
erklärt sich mit `--help`.

> Die Werkzeuge sind eine erste Veröffentlichung und sind noch nicht an einer echten Disc gelaufen (`hd-dvd.sh`: nur am Rohabbild einer Disc); die Befehle der Anleitung sind die in der Praxis verwendeten. Rückmeldungen sind willkommen.

| Werkzeug | Aufgabe |
|---|---|
| `rip.sh` | liest eine DVD (dvdbackup, libdvdcss) oder eine Blu-ray bzw. 4K-UHD-Disc (MakeMKV) entschlüsselt in einen Ordner und bewertet das Ergebnis; übergibt eine HD DVD an `hd-dvd.sh` |
| `hd-dvd.sh` | liest eine HD DVD: Rohabbild der Disc und daraus der Film als MKV |
| `image.sh` | baut aus dem Ordner das Abbild, vergleicht es mit dem Ordner, legt die SHA-256 ab |
| `verify.sh` | prüft Abbilder, gebrannte Discs oder beliebige Dateien gegen die abgelegte Prüfsumme; führt ein Protokoll |
| `file.sh` | kopiert ein Abbild in die Mediathek (lokal oder über ssh) in der Ordnung, die Cinevia liest, und prüft es dort |
| `playlists.py` | listet Blu-ray-Playlists, markiert Schleifen, Gesamtwiedergabe-Listen und Kopien, findet die Folgen einer Serien-Disc |
| `dvd-titles.py` | listet die Titelsätze einer DVD und weist auf Lockvogel-Titel hin |
| `remux.sh` | schreibt eine Playlist ohne Neukodierung als MKV |
| `burn.sh` | brennt ein Abbild und liest die Disc zurück |
| `inventory.py` | liest und schreibt die Bestandsliste `existing.csv` |

Die Programme, die das Lesen übernehmen (MakeMKV, libdvdcss und die übrigen aus
[Software](docs/software.md)), bringen Sie selbst mit; nichts davon liegt in diesem Repository.

## Grundsätze

- Beschreibt, wie **Sie** **Ihre eigenen** Discs sichern. Die Rechtslage wird je Land sachlich genannt;
  ob Sie es tun, entscheiden Sie selbst.
- **Keine Schlüssel, Schlüsseldatenbanken oder Firmware-Dateien in diesem Repository**, nur Links zu
  ihren Quellen.
- **Keine Filminhalte**, keine Ausschnitte, keine Poster.
- Gute Filme verdienen es, gekauft zu werden.

## Mitmachen

Korrekturen und Erfahrungsberichte sind willkommen: [CONTRIBUTING.md](CONTRIBUTING.md). Bitte halten
Sie sich an die Grundsätze oben; Pull Requests mit Schlüsseln, Firmware oder Filminhalten werden
geschlossen.

## Lizenz

[Apache License 2.0](LICENSE). Von der Jürgen Koller Software GmbH, Impressum: <https://juergenkoller.software>.
