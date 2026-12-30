# HD DVD

HD DVD was the rival of Blu-ray from 2006 to 2008. The discs hold films in full HD, players and drives
are no longer made, and both age. This chapter says which drive you need, how to get the film off the
disc and how to name it so that Cinevia shows it as an HD DVD.
The legal situation by country is in [legal.md](legal.md); whether you do this is your decision.

> **What this is based on:** one disc (a Universal film with an ordinary DVD on the back, 24 GB), read in
> December 2026 with an Xbox 360 HD DVD drive on a Mac, MakeMKV 2.1.0. Other discs, other drives and Linux
> are not tried yet. Reports are welcome.

## In short

1. Connect an **HD DVD drive**, for example the external one made for the Xbox 360. A Blu-ray drive does not
   read HD DVDs, except for a few old combination drives.
2. Insert the disc with the **HD side** facing the laser (below) and run
   ```sh
   tools/rip.sh miami-vice-hddvd "Miami Vice (2006)"
   tools/file.sh miami-vice-hddvd
   ```
3. In Cinevia the film appears as **HD DVD**, next to a DVD, Blu-ray or 4K version of the same film if you have one.

## The drive

The usual choice is Microsoft's external **Xbox 360 HD DVD drive** (it reports itself as Toshiba `DVD/HD
X807616`), second hand. It is an ordinary USB drive with its own power supply: the console is not needed, and
macOS needs no driver. It reads HD DVD, DVD and CD, not Blu-ray.

With a Blu-ray drive connected at the same time, tell the tools which one to use:

```sh
diskutil list external                       # macOS; Linux: lsblk
DRIVE=/dev/disk8 tools/rip.sh miami-vice-hddvd "Miami Vice (2006)"
```

## The right side, the right layer

Many HD DVDs also contain an ordinary DVD of the film, in standard definition:

- **Combo discs** have the HD DVD on one side and the DVD on the other. The small print around the hole says
  which is which. If the DVD side is read, turn the disc over.
- **Twin discs** carry both on the same side, in different layers. An HD DVD drive should show the HD layer; this
  is not tried yet.

The folder on the disc settles it: **`HVDVD_TS`** is the HD DVD, `VIDEO_TS` is the DVD. `rip.sh` looks for it. If it
says "Reading DVD", you are on the DVD side: stop it and turn the disc over. At the end the tool checks that the picture
has at least 720 lines.

## What is on the disc

```
HVDVD_TS/
  FEATURE_1.EVO    the film and the extras: video, audio, subtitles (names differ from disc to disc)
  *.IFO, *.MAP     titles, chapters, jump tables
ADV_OBJ/           menus and playlists (HDi)
AACS/              key blocks and encrypted keys
```

The picture is VC-1, H.264 or, rarely, MPEG-2, up to 1920 × 1080. The sound is mostly Dolby Digital Plus, often
with a Dolby TrueHD track. The protection is AACS, the same family as on Blu-ray ([blu-ray.md](blu-ray.md)); there is no BD+
and no region code.

## How the copy is made

MakeMKV decrypts HD DVDs, but only as an MKV: its `backup` function, which copies a Blu-ray as a folder, fails here
("Backup failed"). So there is no decrypted image of an HD DVD. The tools make two files instead:

| File | What it is | Use |
|---|---|---|
| `Miami Vice (2006) HD DVD.mkv` | the film: every picture and sound as on the disc, not re-encoded, decrypted | **goes into the library** |
| `miami-vice-hddvd.img` | the whole disc, sector by sector, **still encrypted** | master copy; Cinevia cannot play it |

Keep the raw image if you have the space: the disc is then read only once, and extras or other titles can be taken from it
later without the drive.

By hand, on macOS:

```sh
diskutil list external                                     # which disk is it? here /dev/disk8
dd if=/dev/rdisk8 of=miami-vice-hddvd.img bs=1m            # Linux: if=/dev/sr0 bs=1M
makemkvcon -r --minlength=600 info iso:miami-vice-hddvd.img    # TINFO:<title>,9 is the running time
mkdir out
makemkvcon --minlength=600 mkv iso:miami-vice-hddvd.img 0 out  # 0 = number of the longest title
mv out/*.mkv "Miami Vice (2006) HD DVD.mkv"
```

On the disc above, picture and sound of the MKV made from the raw image were identical to the one read from the disc. If
MakeMKV does not open the image of another disc, use `disc:0` instead of `iso:...`; `rip.sh` does that by itself.

Times for 24 GB: raw image 53 minutes, MKV from it under 2 minutes, decoding the film once as a check 11 minutes.

## If MakeMKV fails

- **"Backup failed":** the `backup` function was used. Take `mkv`, as above.
- **No titles, or a message about the key:** the beta key has expired, see [software.md](software.md).
- **It hangs or crashes while opening the disc:** users of the
  [MakeMKV forum](https://forum.makemkv.com/forum/viewtopic.php?p=138984) report this for some discs and versions
  (among them 1.17). Try the current version first; 2.1.0 worked here.
- **Read errors:** clean the disc and read it again. HD DVDs from some pressing plants are known to fail with age, so
  do not put this off. Reading errors are explained in [checking.md](checking.md).

## In Cinevia

- **The name decides.** Nothing in the MKV tells an HD DVD from a Blu-ray. Write **`HD DVD`** at the end of the file name:
  `Miami Vice (2006) HD DVD.mkv`. Without it the film is listed as Blu-ray. `rip.sh` adds it. Needs server 2.1 or newer.
- **Versions stay separate:** DVD, Blu-ray, 4K and HD DVD of a film are separate entries, each with its badge.
- **VC-1 needs app 1.0.1 or newer.** Many HD DVDs use this video format; app 1.0 does not play it directly.
  Interlaced VC-1 (some concerts and series) is not supported.
- **The raw image** is recognised as an encrypted HD DVD if it lies in a source, but does not play. Keep it outside the
  library; `file.sh` files only the MKV.
