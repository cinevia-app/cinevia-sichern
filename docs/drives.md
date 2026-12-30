# Drives

What a drive must be able to do depends on the disc. This chapter says which drives read what, how a
drive becomes able to read 4K UHD discs, and what to do when a USB drive drops out in the middle of a disc.

State of the hardware information: October 2026. Drive models and firmware change; the linked guide in
the MakeMKV forum is kept current by its author.

## What each kind of disc needs

| Disc | Drive | Software |
|---|---|---|
| DVD | any DVD or Blu-ray drive | libdvdcss ([dvd.md](dvd.md)) |
| Blu-ray | any Blu-ray drive | MakeMKV ([blu-ray.md](blu-ray.md)) |
| 4K UHD | a BDXL-capable Blu-ray drive in **LibreDrive** mode | MakeMKV ([4k-uhd.md](4k-uhd.md)) |
| HD DVD | an HD DVD drive, for example the external one of the Xbox 360 | MakeMKV ([hd-dvd.md](hd-dvd.md)) |

A 4K UHD disc has three layers (66 or 100 GB) in the BDXL format, so the drive must read BDXL at all.
Beyond that, a drive's firmware answers the questions AACS 2 asks only to a licensed player, and it
encrypts what it sends over the cable (bus encryption). **LibreDrive** is the mode in which MakeMKV
talks to the drive's hardware directly, past those firmware rules: the drive then hands over the raw
sectors of any disc. LibreDrive is a property of the combination of drive model and firmware version.
It does not decrypt anything by itself; that is MakeMKV's job once it has the data.

Whether your drive is in LibreDrive mode: start MakeMKV with a disc in the drive and read the drive
information on the right, or ask on the command line:

```sh
makemkvcon info disc:0 | grep -i libredrive
```

| MakeMKV says | Meaning |
|---|---|
| `Using LibreDrive mode` / Status: Enabled | 4K UHD discs can be read |
| Status: Possible, not yet enabled | the drive can do it, but needs another firmware version |
| OS access mode / Status: Not possible | no LibreDrive: DVD and Blu-ray only |

## Drives for 4K UHD

The MakeMKV forum keeps the reference list, with the firmware version for each model:
[Ultimate UHD Drives Flashing Guide](https://forum.makemkv.com/forum/viewtopic.php?f=16&t=19634).
It sorts drives into two groups:

- **Pioneer** drives that left the factory with a firmware from before December 2022 work as they are,
  for example the internal BDR-S12, BDR-212, BDR-S13 and the external BDR-XD07, BDR-XD08, BDR-X12, BDR-X13.
  For Pioneer firmware from December 2022 on there is no public way back to an older version.
- **LG and ASUS** drives built on the MediaTek MT1959 chip all need a different firmware first:
  5.25" drives such as LG WH16NS40, WH16NS60, BH16NS40, BH16NS55, ASUS BW-16D1HT and the external ASUS
  BW-16D1X-U (its LG-based revision); slim drives such as LG BU40N, BP50NB40, BP60NB10 and the external
  Verbatim 43888, which has a BU40N inside. The guide's choice for the 5.25" drives is the firmware
  "WH16NS60 1.02", for slim drives "BU40N 1.03" or "BP60NB10 1.02".

Most of these models are no longer made: Hitachi-LG ended its Blu-ray drives in 2025, Pioneer left
the PC drive business the same year. What is still sold new is mostly slim external drives; 5.25" drives
come from remaining stock or second hand, often already flashed. Slim drives draw their power from USB
and are reported as less durable under hours of 4K UHD reading; a 5.25" drive with its own power
supply is the sturdier choice for a large collection.

## Changing the firmware

This repository contains no firmware and does not link to firmware files. The guide above links the
files it has tested and names the exact one for each model and hardware revision.

The tool is part of MakeMKV: `makemkvcon f` (the same program is also installed as `sdftool`).
On macOS it lives in `/Applications/MakeMKV.app/Contents/MacOS/`. The steps, in outline:

```sh
makemkvcon f -l                                   # list drives; note the drive's id (/dev/sr0, /IOBDServices/...)
curl -fsSLO https://www.makemkv.com/sdf.bin       # MakeMKV's table of drive platforms
makemkvcon f -d <drive> -f sdf.bin rawflash enc -i <firmware file>.bin
```

Whether the last argument is `enc`, `main` or `main,enc` depends on the model and on the firmware it
runs now; take it from the guide. Then disconnect the drive from power, reconnect it and check the
LibreDrive status as above.

Facts to know before you do it:

- A flash with the wrong file or an interrupted flash can leave the drive unusable.
- Do not count on a way back. For some models the original firmware exists only in encrypted form and
  is not available anywhere; the tool cannot save it from the drive.
- Drives in a USB enclosure can be flashed if the enclosure's bridge chip passes the commands through.
  Most do; some newer enclosures do not, and then the drive has to be connected by SATA for the flash.
- A drive sold as one model can exist in several hardware revisions with different chips. The guide
  tells them apart by the firmware string the drive reports.

## Enclosures, cables, power

A 5.25" drive needs 12 V. The power supplies that come with enclosures are often rated just high
enough for a drive at its factory settings; with LibreDrive the drive spins a three-layer disc at
full speed, and that is where weak supplies give up. What the forum reports agree on:

- a power supply with at least 2 A on 12 V, better 3 A or more;
- a bridge chip that passes SCSI commands through (needed for LibreDrive and for flashing);
- a short cable, directly at the computer, no hub; on Macs with both kinds of port, a USB-C or
  Thunderbolt port instead of a USB-A port that sits behind an internal hub.

Enclosures and adapters with documented success in the forum: ICY BOX IB-525-U3 (JMicron JMS578,
12 V 3 A), Inateck UA1001, Unitek Y-1039 and Y-1099, OWC Mercury Pro. A 5.25" drive taken out of its
original external case is an ordinary SATA drive and works in any of these.

## When the drive drops out

The typical picture: a normal Blu-ray reads for hours, a 4K UHD disc stops after a minute or two.
On macOS MakeMKV then prints

```
OS error - (ipc/send) invalid destination port
```

on Linux the kernel log shows the USB device resetting and `/dev/sr0` reappearing. `rip.sh` recognises
this ("the drive lost its connection while reading") and stops, because MakeMKV would otherwise leave a
backup folder that looks complete and is not.

The message is not about the disc and not about decryption. The operating system lost the drive
while MakeMKV was reading: the device was disconnected and found again. The causes, by how often
they are reported, and what helps:

1. **Power.** The supply or the USB port cannot deliver the peak the drive draws at full speed.
   A stronger 12 V supply (3 A or more) or a powered enclosure is the fix confirmed most often.
2. **The drive is stuck on a bad spot.** While it retries an unreadable sector it stops answering,
   the system declares it dead and resets it. Clean the disc. Three-layer discs produce this far
   more often than Blu-rays, and so do scratches and the outer edge of a disc.
3. **Speed.** Reading slower lowers both the power peak and the number of retries. MakeMKV has no
   switch for it; the speed is set per drive in its settings file (`~/.MakeMKV/settings.conf`
   on Linux, `~/Library/MakeMKV/settings.conf` on macOS) with a line `speed_<drive id> = "..."`.
   The value lists maximum speeds in MB/s per kind of disc: `0=99;U1=18;U2=18;U3=18` leaves DVD and
   Blu-ray unlimited and holds 4K UHD discs (one, two, three layers) to about 4x. MakeMKV writes the line
   with the right drive id itself when you open and close its preferences with the drive connected;
   then edit the value. Since version 1.18.2 it is reported not to write the line for newly found
   drives any more; a line that exists keeps working. Pioneer drives have a mode switch instead:
   `makemkvcon f -d <drive> -t pioneer speed set 1` (0 default, 1 performance, 2 quiet).
4. **Port and cable.** Another port, a shorter cable, no hub.
5. **Heat.** After an hour of continuous reading a drive can hang until it has cooled down.
   Disconnect it and give it half an hour.

To tell power from a stuck drive, watch the drive when it happens. It has its own 12 V circuit: if
the disc keeps spinning and the eject button answers at once, only the USB side reset (bridge,
cable, port). If the disc spins down and up again or the button is dead until you pull the power,
the drive itself hung or its supply sagged.

On macOS the system log shows the moment and what came before it:

```sh
log stream --info --predicate 'subsystem == "com.apple.iokit.IOUSBHost" OR eventMessage CONTAINS "USBMSC" OR eventMessage CONTAINS "terminateDevice" OR eventMessage CONTAINS "IOSCSI"'
```

A series of SCSI timeouts and resets before `terminateDevice` points to a drive that hung; a
disconnect out of nowhere points to power or the bridge. On Linux: `dmesg --follow`.

Two rules that save time:

- Never run two programs that read from the same drive at the same time.
- After a disconnect, throw away what the interrupted run produced and start again. The drive
  comes back under a new device name, and reads issued before the reset fail at once.
