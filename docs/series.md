# Series

A series disc holds several episodes, a "play all" list, often extras, and nothing on it says in
plain text which playlist is which episode. This chapter is about getting the episodes into the
right order.

## One disc, one image, one name

Read every disc like a film and give it a title that names the series and the episodes it holds:

```sh
tools/rip.sh the-x-files-s01-d1 "The X-Files S01E01-E04"
tools/rip.sh the-x-files-s01-d2 "The X-Files S01E05-E08"
```

Cinevia reads the range from the name (through the inventory or the file name, [filing.md](filing.md))
and looks at the disc. If the disc has exactly as many suitable pieces as the name has episodes, it
creates one episode per piece, **in the order of the playlist numbers** (for DVDs: of the titles).
Otherwise the image stays one title named "The X-Files S01E01-E04".

A piece is suitable if it runs between 15 and 90 minutes and is not a copy of another piece. If
there are more pieces than episodes, Cinevia drops, one kind after another: the piece that is as long
as all the others together ("play all"), collections of short parts, further playlists that mainly
use a clip already taken, pieces shorter than 60 % of the median, and finally keeps a block of
consecutively numbered playlists.

`playlists.py` applies the same rule, so you see the result before you file anything:

```sh
tools/playlists.py archive/the-x-files-s01-d1/backup --episodes 4
```

```
4 episodes, in disc order:
  episode 1: playlist 00001  0:45:12  7.91 GB
  episode 2: playlist 00002  0:44:58  7.88 GB
  ...
```

"No clear match" means Cinevia will not split this disc under this name. Usually the count in the
name is wrong (a double-length pilot is one piece, not two) or the disc holds an extra as long as an
episode. `playlists.py <folder> --all` shows everything.

## Is disc order the episode order?

Mostly yes. Not always: playlists are numbered in the order the authoring studio created them, and
menus can point anywhere. Even consecutive numbers prove nothing: on one disc playlists 00797 to
00800 were episodes 10 to 13, but not in that order. Three sources on the disc itself tell you the
intended order, and one outside it. Use them in this order.

### 1. The "play all" playlist

The surest source. The disc's own "play all" function is a playlist (often 00001) that plays the
episode clips one after another, in the order the publisher wants them watched. `playlists.py` marks
it `play-all`; its detail view names, for each clip, the playlist that plays that clip alone:

```sh
tools/playlists.py archive/show-s02-d1/backup --playlist 10
```

```
clips, in playing order:
  00007.m2ts  0:42:10  = playlist 00003
  00005.m2ts  0:43:01  = playlist 00001
  00006.m2ts  0:42:44  = playlist 00002
```

Here episode 1 is playlist 00003, not 00001. Some discs have several play-all lists (with and
without recaps, per language); they agree on the order.

### 2. Sony discs: the playbackconfig.xml of the active project

Blu-rays authored with Sony's BD-J framework describe their content in XML files. They are not
packed into a `.jar` archive: they lie as plain files in a folder under `BDMV/JAR/`, on the discs
examined `BDMV/JAR/00001/`.

```sh
cd archive/show-s02-d1/backup/BDMV/JAR
ls 00001/ | grep -i -E 'playbackconfig|projectsettings|stringtable'
```

```
ProjectSettingsFileName.xml
p1_playbackconfig.xml
p1_projectsettings.xml
p2_uk_playbackconfig.xml
p2_uk_projectsettings.xml
p2_uk_stringtable.txt
```

One disc can carry **several projects**, each with its own prefix (`p1_`, `p2_uk_`): earlier states
of the authoring, or editions for other countries. Only one of them is active, and
`ProjectSettingsFileName.xml` says which:

```sh
cat 00001/ProjectSettingsFileName.xml          # names e.g. p2_uk_projectsettings.xml
```

The playbackconfig file with the same prefix (here `p2_uk_playbackconfig.xml`) is the one that
counts. **Ignore the others.** They are not harmless duplicates: on a real disc the inactive
`p1_playbackconfig.xml` was outdated and named playlists 763 to 766 for the episodes, while the
active file named 783 to 786, which was right.

In the active file every feature has a name and a playlist:

```sh
grep -E '<Name>|<playlistID>' 00001/p2_uk_playbackconfig.xml
```

```
<Name>EP_Espisode 1</Name>
<playlistID>783</playlistID>
<Name>EP_Espisode 2</Name>
<playlistID>784</playlistID>
```

The episodes are the entries named `EP_Espisode N` (the misspelling is on the disc; search for
`EP_E`), and `N` is the episode's position on this disc. The episode titles as the menu shows them
are in the `*_stringtable.txt` of the same project. Check the playlist numbers against
`playlists.py`: every number of the active project exists on the disc, with the running time of an
episode.

### 3. Other BD-J menus: the menu pictures

Java menus of other studios have no such list, but they draw the episode selection from pictures,
and a picture can be matched to the episode it was taken from. Loose folders under `BDMV/JAR/` are
searched directly; `.jar` files are zip archives and are unpacked first (`unzip -o -q <file>.jar -d
<folder>`).

```sh
cd archive/show-s02-d1/backup/BDMV/JAR
find . -iname '*.png' -o -iname '*.jpg' | sort
```

**Scene pictures, one file per episode.** Typical are backgrounds or thumbnails numbered in menu
order, such as `res/Images/JTS/jts1_bg.png`, `jts2_bg.png`, ... Each shows a scene of its episode.
Compare them with still frames from the beginnings of the chapters of each candidate playlist; the
chapter times are in the detail view of `playlists.py`, and ffmpeg writes a frame (from the remuxed
MKV, or straight from the clip the playlist plays):

```sh
ffmpeg -ss 0:12:30 -i BDMV/STREAM/00007.m2ts -frames:v 1 still-00003-ch3.png
```

**Thumbnails cut from one sheet.** Other discs keep all thumbnails in a single picture and describe
the cut-outs in an XML file: in `resources.xml`, a group such as `episodesSelectionThumbnails`
points to rectangles in `composite2.png`, in menu order. Cut out the rectangles and compare each
with the frames of every candidate episode by machine:

1. Reduce the thumbnail and the frames to 64x36 pixels, greyscale. Four frames per second of the
   episode are enough:

   ```sh
   ffmpeg -i BDMV/STREAM/00007.m2ts -vf fps=4,scale=64:36,format=gray -f rawvideo 00007.gray
   ffmpeg -i thumb1.png -vf scale=64:36,format=gray -f rawvideo thumb1.gray
   ```

   Every 2304 bytes of the output are one frame.
2. For each thumbnail and each episode, take the highest correlation coefficient between the
   thumbnail and any frame of the episode.
3. The right episode stands out: on real discs the matching episode reached 0.86 to 0.98, every
   other one stayed below 0.7.

Thumbnails in portrait format (a face cut out of a wide frame) do not match this way. For those,
look at the chapter stills yourself, as above.

Discs with classic menus (HDMV, no Java) keep their buttons inside the clips; there, use the other
sources.

### 4. Running times

Episodes differ in length by seconds to minutes. An episode guide with running times, or the back
of the box, matched against the times `playlists.py` prints, confirms an order or exposes a swap.
Blu-ray running times are a few percent longer than those of DVDs sold in PAL countries, which
play 4 % fast.

Whatever source you use: play the first minute of the first and the last episode of a disc before
you file a whole season on the strength of it.

## When the order on the disc is not the episode order

Cinevia assigns episodes in playlist order. If your check shows a different order, name the episodes
yourself: write each one as its own file with `remux.sh`, which copies the playlist into an MKV
without re-encoding, and file those instead of the image.

```sh
tools/remux.sh --to-library --playlist 3 --title "Show S02E01" show-s02-d1
tools/remux.sh --to-library --playlist 1 --title "Show S02E02" show-s02-d1
tools/remux.sh --to-library --playlist 2 --title "Show S02E03" show-s02-d1
```

Keep the image in your working archive or on a second disk as the backup; in the library the three
MKV files are what Cinevia shows. Do not file both in the same source, or every episode appears twice.

## Bonus discs

A disc with nothing but extras has no place in the episode numbering. Leave it out of the library, or
file it under a plain title of its own ("Show Season 2 Bonus"), without `S02E..` in the name; with an
episode range in its name its extras would be taken for episodes.

Extras on an episode disc are harmless: the rule above sorts them out by length, and they stay inside
the image.

## Series on DVD

The same naming applies. A DVD's pieces are its titles; `dvd-titles.py --list` shows the title sets with
running time and size, and `lsdvd` (a separate program) lists titles and chapters. DVDs have no
play-all playlist to consult; use the menu and running times.

## Naming, in short

| Disc holds | Title |
|---|---|
| episodes 1 to 4 of season 1 | `Show S01E01-E04` |
| one episode | `Show S01E05` |
| a whole season on one disc | `Show S03E01-E10` (with the range, so that it is split) |
| a series with a year in its name | `Show (2004) S01E01-E04` |

`S1E2`, `s01e02` and `1x02` are read too. Specials have no agreed numbering; `S00E01` keeps them
together under season 0.
