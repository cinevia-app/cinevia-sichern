# Software

Everything the guide and the tools use, where it comes from and how to install it on macOS and Linux.
Nothing here is bundled with this repository.

| Program | For | Needed by |
|---|---|---|
| [MakeMKV](https://www.makemkv.com/) (`makemkvcon`) | reading and decrypting Blu-ray, 4K UHD and HD DVD discs | `rip.sh`, `hd-dvd.sh` |
| [libdvdcss](https://www.videolan.org/developers/libdvdcss.html) | decrypting DVDs (CSS) | `rip.sh` through dvdbackup |
| [dvdbackup](https://dvdbackup.sourceforge.net/) | mirroring a DVD's structure | `rip.sh` |
| mkisofs ([schilytools](https://codeberg.org/schilytools/schilytools)) or genisoimage | building DVD images, and Blu-ray images on Linux | `image.sh` |
| [ffmpeg](https://ffmpeg.org/) and ffprobe with libbluray | MKV files from a playlist, decode tests | `remux.sh`, `hd-dvd.sh` (without libbluray) |
| cdrecord (cdrtools/schilytools) or growisofs | burning | `burn.sh` |
| Python 3.8 or newer, bash, rsync, ssh | the tools themselves | all |

The tools run on macOS and Linux. `--help` on each of them lists what it needs; a missing program is
reported by name.

## macOS

With [Homebrew](https://brew.sh/):

```sh
brew install libdvdcss dvdbackup cdrtools ffmpeg
```

- `cdrtools` brings `mkisofs` and `cdrecord`.
- Blu-ray images are built with `newfs_udf` and `hdiutil`, which are part of macOS.
- `remux.sh` needs an ffmpeg with the `bluray` protocol. Check with `ffmpeg -protocols | grep bluray`.
  If the line is missing, your ffmpeg was built without libbluray; build ffmpeg with
  `--enable-libbluray` or use a build that includes it.
- **MakeMKV:** download the disk image from [makemkv.com/download](https://www.makemkv.com/download/)
  and copy the app to `/Applications`. The app is not signed by Apple: after the first start attempt,
  allow it under System Settings > Privacy & Security ("Open Anyway"). The command line program is
  `/Applications/MakeMKV.app/Contents/MacOS/makemkvcon`; the tools find it there.

## Linux

Debian, Ubuntu, Raspberry Pi OS:

```sh
sudo apt install dvdbackup genisoimage ffmpeg rsync udisks2 dvd+rw-tools
sudo apt install libdvd-pkg && sudo dpkg-reconfigure libdvd-pkg     # downloads and builds libdvdcss
```

Arch Linux:

```sh
sudo pacman -S dvdbackup cdrtools libdvdcss ffmpeg rsync udisks2 dvd+rw-tools
```

Other distributions carry the same programs under the same or similar names; libdvdcss is often in a
separate repository (Fedora: RPM Fusion).

- `udisks2` lets `image.sh` and `remux.sh` mount an image without root (`udisksctl`). Without it,
  and when not running as root, `image.sh` builds the image but cannot compare its content with the
  backup folder; it says so and shows the command to do it by hand.
- **MakeMKV** for Linux comes as two source packages (`makemkv-oss`, `makemkv-bin`) from the
  [Linux thread in the forum](https://forum.makemkv.com/forum/viewtopic.php?f=3&t=224), which also has the
  build steps. According to the distributions that package it, `makemkv-bin` contains `makemkvcon` for x86, amd64
  and 64-bit ARM (Raspberry Pi 4 and 5 with a 64-bit system). Your user needs access to the drive: membership in the group
  `cdrom` and read/write access to the matching `/dev/sg*` device.
- Debian and Ubuntu do not package the original `cdrecord`. Burn there with `growisofs`
  ([checking.md](checking.md)).

## MakeMKV: licence and key

MakeMKV is shareware. Reading DVDs is free. The Blu-ray and 4K UHD functions run for a trial period
after installation and then need a registration key. There are two kinds:

- a purchased key ([makemkv.com/buy](https://www.makemkv.com/buy/)), valid for all versions and platforms
  without expiry;
- the **beta key**, free while MakeMKV is in beta. The author posts the current one in the forum:
  [MakeMKV is free while in beta](https://forum.makemkv.com/forum/viewtopic.php?f=5&t=1053). It expires
  every one to two months, and a new one appears in the same post.

Enter the key in the app under Help > Register, or on the command line:

```sh
makemkvcon reg <key>
```

When a beta key has expired MakeMKV says so in its log ("This application version is too old" or a
registration message) and refuses Blu-ray functions until you enter the current key or install the
current version.

Where MakeMKV keeps its settings and data, which matters for the key database in
[4k-uhd.md](4k-uhd.md):

| System | Folder |
|---|---|
| macOS | `~/Library/MakeMKV/` |
| Linux | `~/.MakeMKV/` |
| Windows | `C:\Users\<name>\.MakeMKV\` |

MakeMKV loads disc keys from its server when it meets a disc it has no key for. That needs internet
access, which is on by default (Preferences > General).

## MakeMKV on the command line

`rip.sh` runs this for a Blu-ray or 4K UHD disc:

```sh
makemkvcon backup --decrypt --cache=1024 --noscan --progress=-same disc:0 <folder>
```

| Part | Meaning |
|---|---|
| `backup` | copy the whole disc as files, same structure as on the disc |
| `--decrypt` | write the stream files decrypted; without it the copy stays encrypted, 1:1 |
| `--cache=1024` | read buffer in MB |
| `--noscan` | do not touch other drives |
| `--progress=-same` | progress lines into the normal output |
| `disc:0` | the first drive; `disc:1` the second; on Linux also `dev:/dev/sr0` |

`makemkvcon info disc:0` prints what MakeMKV sees on the disc, `makemkvcon -r info disc:9999` lists the drives.
The full description is in [usage.txt](https://www.makemkv.com/developers/usage.txt).

As of October 2026: version 2.0.0 reads discs, but its `makemkvcon` crashes when it is given a
decrypted backup folder or image as the source (`file:` or `iso:` without an AACS folder). The tools
here never do that; `remux.sh` uses ffmpeg for this reason.

## Other programs

- **VLC, mpv, Kodi** play DVDs through libdvdcss and can play Blu-rays through
  [libaacs](https://www.videolan.org/developers/libaacs.html) with a key database ([blu-ray.md](blu-ray.md)).
  The same libraries are what open-source tools use to read discs.
- **ddrescue** copies a damaged disc sector by sector and retries bad spots. The result is still
  encrypted, exactly as on the disc.
- Commercial Windows programs for 4K UHD fetch their keys from the vendor's server for each disc and
  stop working when that server does. The way described in this guide keeps working offline once a
  disc's key is on your machine.
