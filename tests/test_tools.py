#!/usr/bin/env python3
"""Tests for the tools. They need no drive and no disc: playlists and DVD title sets are
synthesized here, a few bytes each. Run from the repository root:

    python3 -m unittest discover -s tests -v
"""
import json
import os
import platform
import shutil
import struct
import subprocess
import sys
import tempfile
import unittest

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TOOLS = os.path.join(ROOT, "tools")
TICKS = 45000


def run(*cmd, env=None, check=True):
    e = dict(os.environ, CINEVIA_SICHERN_CONFIG=os.devnull)
    for k in ("WORK_DIR", "LIBRARY", "LAYOUT", "DRIVE", "MKISOFS"):
        e.pop(k, None)
    e.update(env or {})
    r = subprocess.run(cmd, capture_output=True, text=True, env=e)
    if check and r.returncode != 0:
        raise AssertionError(f"{cmd}: exit {r.returncode}\n{r.stdout}\n{r.stderr}")
    return r


def text(path):
    with open(path) as f:
        return f.read()


def tool(name, *args, **kw):
    if name.endswith(".py"):
        return run(sys.executable, os.path.join(TOOLS, name), *args, **kw)
    return run("bash", os.path.join(TOOLS, name), *args, **kw)


def mpls(items, audio=("eng", "ger"), subtitles=("eng",), chapters=(0,)):
    """A playlist file: items = [(clip, seconds, connection_condition)]."""
    def stream(pid, attrs):
        return bytes([9, 1]) + struct.pack(">H", pid) + bytes(6) + bytes([5]) + attrs
    stn = b"".join([stream(0x1011, bytes([0x1B, 0x61, 0, 0, 0]))]
                   + [stream(0x1100 + i, bytes([0x86, 0x61]) + l.encode() + b"") for i, l in enumerate(audio)]
                   + [stream(0x1200 + i, bytes([0x90]) + l.encode() + bytes(1)) for i, l in enumerate(subtitles)])
    stn = bytes(2) + bytes([1, len(audio), len(subtitles), 0, 0, 0, 0]) + bytes(5) + stn
    stn = struct.pack(">H", len(stn) + 2) + bytes(0) + stn
    body = b""
    for n, (clip, seconds, connection) in enumerate(items):
        item = (clip.encode() + b"M2TS" + struct.pack(">H", connection) + bytes(1)
                + struct.pack(">II", 90000, 90000 + int(seconds * TICKS)) + bytes(12))
        if n == 0:
            item += stn
        body += struct.pack(">H", len(item)) + item
    playlist = struct.pack(">IHHH", len(body) + 6, 0, len(items), 0) + body
    marks = b"".join(bytes([0, 1]) + struct.pack(">HIHI", 0, 90000 + int(c * TICKS), 0xFFFF, 0) for c in chapters)
    marks = struct.pack(">IH", len(marks) + 2, len(chapters)) + marks
    return b"MPLS0200" + struct.pack(">III", 40, 40 + len(playlist), 0) + bytes(20) + playlist + marks


def series_disc(root):
    """Four episodes, a copy of the first, a play-all list and an obfuscation loop."""
    os.makedirs(os.path.join(root, "BDMV", "PLAYLIST"))
    os.makedirs(os.path.join(root, "BDMV", "STREAM"))
    os.makedirs(os.path.join(root, "AACS"))
    lengths = {"00001": 2520, "00002": 2580, "00003": 2550, "00004": 2610}
    lists = {n: [(n, s, 1)] for n, s in lengths.items()}
    lists["00005"] = [("00001", 2520, 1)]
    lists["00010"] = [(n, s, 1) for n, s in lengths.items()]
    lists["00020"] = [("00009", 10, 1)] * 400
    for name, items in lists.items():
        with open(os.path.join(root, "BDMV", "PLAYLIST", name + ".mpls"), "wb") as f:
            f.write(mpls(items, chapters=(0, 600, 1200)))
    for i, clip in enumerate(list(lengths) + ["00009"]):
        with open(os.path.join(root, "BDMV", "STREAM", clip + ".m2ts"), "wb") as f:
            f.write(os.urandom(4096 * (5 - i)))
    with open(os.path.join(root, "BDMV", "index.bdmv"), "wb") as f:
        f.write(b"INDX0200" + bytes(64))
    with open(os.path.join(root, "AACS", "Unit_Key_RO.inf"), "wb") as f:
        f.write(bytes(32))


def title_set(folder, number, h, m, s, megabytes):
    bcd = lambda x: (x // 10) << 4 | x % 10
    table = struct.pack(">H", 1) + bytes(6) + bytes(4) + struct.pack(">I", 16) + bytes(4) + bytes([bcd(h), bcd(m), bcd(s), 0x40])
    ifo = bytearray(2048) + table + bytes(64)
    ifo[0xCC:0xD0] = struct.pack(">I", 1)
    with open(os.path.join(folder, f"VTS_{number:02d}_0.IFO"), "wb") as f:
        f.write(ifo)
    with open(os.path.join(folder, f"VTS_{number:02d}_1.VOB"), "wb") as f:
        f.truncate(megabytes * 1000000)


class Playlists(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp()
        series_disc(self.tmp)

    def tearDown(self):
        shutil.rmtree(self.tmp)

    def test_flags(self):
        d = json.loads(tool("playlists.py", self.tmp, "--json").stdout)
        by = {x["name"]: x for x in d["playlists"]}
        self.assertEqual(len(by), 7)
        self.assertIn("loop", by["00020"]["flags"])
        self.assertEqual(round(by["00020"]["unique"]), 10)
        self.assertIn("play-all", by["00010"]["flags"])
        self.assertIn("copy of 00001", by["00005"]["flags"])
        self.assertEqual(by["00002"]["flags"], [])
        self.assertNotEqual(d["main"], "00020")

    def test_tracks_and_chapters(self):
        x = json.loads(tool("playlists.py", self.tmp, "--playlist", "2", "--json").stdout)
        self.assertEqual(round(x["duration"]), 2580)
        self.assertEqual([t["language"] for t in x["streams"]["audio"]], ["eng", "ger"])
        self.assertEqual(x["streams"]["audio"][0]["codec"], "DTS-HD MA")
        self.assertEqual(x["streams"]["subtitles"][0]["pid"], 0x1200)
        self.assertEqual(x["chapters"], [0.0, 600.0, 1200.0])

    def test_episodes(self):
        r = tool("playlists.py", self.tmp, "--episodes", "4", "--json")
        d = json.loads(r.stdout)
        self.assertTrue(d["match"])
        self.assertEqual([e["playlist"] for e in d["episodes"]], ["00001", "00002", "00003", "00004"])
        r = tool("playlists.py", self.tmp, "--episodes", "6", check=False)
        self.assertEqual(r.returncode, 1)
        self.assertIn("No clear match", r.stdout)

    def test_table(self):
        out = tool("playlists.py", self.tmp, "--all").stdout
        self.assertIn("play-all", out)
        self.assertIn("loop", out)


class DvdTitles(unittest.TestCase):
    def test_decoy(self):
        with tempfile.TemporaryDirectory() as tmp:
            v = os.path.join(tmp, "VIDEO_TS")
            os.mkdir(v)
            title_set(v, 1, 2, 0, 0, 1)
            title_set(v, 2, 1, 40, 0, 5)
            r = tool("dvd-titles.py", tmp, "--list", check=False)
            self.assertEqual(r.returncode, 1)
            self.assertIn("DECOY", r.stdout)
            self.assertIn("most data VTS_02 1:40:00", r.stdout)

    def test_ok(self):
        with tempfile.TemporaryDirectory() as tmp:
            title_set(tmp, 1, 1, 40, 0, 5000)
            title_set(tmp, 2, 0, 5, 0, 1)
            r = tool("dvd-titles.py", tmp)
            self.assertTrue(r.stdout.startswith("ok"))


class Inventory(unittest.TestCase):
    def test_roundtrip(self):
        with tempfile.TemporaryDirectory() as tmp:
            f = os.path.join(tmp, "sub", "existing.csv")
            tool("inventory.py", "--file", f, "set", "the-matrix", "title", "The Matrix; reloaded (2003)", "format", "Blu-ray")
            tool("inventory.py", "--file", f, "set", "dune", "title", "Dune (2021)")
            tool("inventory.py", "--file", f, "set", "the-matrix", "sha256", "ab" * 32)
            self.assertEqual(tool("inventory.py", "--file", f, "get", "the-matrix", "title").stdout.strip(), "The Matrix; reloaded (2003)")
            self.assertEqual(tool("inventory.py", "--file", f, "get", "dune", "sha256").stdout.strip(), "")
            head = text(f).splitlines()[0].split(";")
            # The columns the Cinevia server reads
            for c in ("short_name", "title", "format", "sha256"):
                self.assertIn(c, head)
            self.assertEqual(len(text(f).splitlines()), 3)
            self.assertEqual(tool("inventory.py", "--file", f, "get", "nothing", "title").stdout.strip(), "")
            self.assertNotEqual(tool("inventory.py", "--file", f, "set", "dune", "colour", "x", check=False).returncode, 0)


class Shell(unittest.TestCase):
    def test_help(self):
        for t in ("rip.sh", "image.sh", "verify.sh", "burn.sh", "file.sh", "remux.sh", "hd-dvd.sh"):
            r = tool(t, "--help")
            self.assertIn("Usage:", r.stdout, t)
            self.assertNotIn("shellcheck", r.stdout, t)
            self.assertEqual(tool(t, check=False).returncode, 2, t)

    def test_settings_precedence(self):
        with tempfile.TemporaryDirectory() as tmp:
            cfg = os.path.join(tmp, "config")
            with open(cfg, "w") as f:
                f.write('WORK_DIR="/from/file"\nLAYOUT="title"\n')
            show = 'source "$1"; echo "$WORK_DIR|$LAYOUT|$MAKEMKV_SOURCE"'
            common = os.path.join(TOOLS, "common.sh")
            self.assertEqual(run("bash", "-c", show, "_", common, env={"CINEVIA_SICHERN_CONFIG": cfg}).stdout.strip(),
                             "/from/file|title|disc:0")
            self.assertEqual(run("bash", "-c", show, "_", common, env={"CINEVIA_SICHERN_CONFIG": cfg, "WORK_DIR": "/from/env"}).stdout.strip(),
                             "/from/env|title|disc:0")

    def test_bad_name(self):
        r = tool("image.sh", "Bad Name", check=False)
        self.assertNotEqual(r.returncode, 0)
        self.assertIn("short name", r.stderr)


def can_build_image():
    if platform.system() == "Darwin":
        return shutil.which("newfs_udf") is not None and shutil.which("rsync") is not None
    return (shutil.which("mkisofs") or shutil.which("genisoimage")) is not None and shutil.which("rsync") is not None


@unittest.skipUnless(can_build_image(), "needs newfs_udf (macOS) or mkisofs/genisoimage (Linux), and rsync")
class ImageVerifyFile(unittest.TestCase):
    """image.sh, verify.sh and file.sh on a made-up Blu-ray folder."""

    def test_chain(self):
        with tempfile.TemporaryDirectory() as tmp:
            work, lib = os.path.join(tmp, "work"), os.path.join(tmp, "library")
            series_disc(os.path.join(work, "archive", "show-s01-d1", "backup"))
            env = {"WORK_DIR": work, "LIBRARY": lib}
            inv = os.path.join(work, "existing.csv")
            tool("inventory.py", "--file", inv, "set", "show-s01-d1", "title", "Show S01E01-E04", "format", "Blu-ray")

            r = tool("image.sh", "show-s01-d1", env=env)
            img = os.path.join(work, "archive", "show-s01-d1", "show-s01-d1.img")
            self.assertTrue(os.path.exists(img), r.stdout + r.stderr)
            sha = tool("inventory.py", "--file", inv, "get", "show-s01-d1", "sha256").stdout.strip()
            self.assertEqual(len(sha), 64)
            self.assertEqual(text(img + ".sha256"), f"{sha}  show-s01-d1.img\n")
            self.assertIn("BD-R 25 GB", tool("inventory.py", "--file", inv, "get", "show-s01-d1", "target_medium").stdout)
            self.assertNotEqual(tool("image.sh", "show-s01-d1", env=env, check=False).returncode, 0)  # never overwrites

            tool("verify.sh", "show-s01-d1", env=env)
            tool("verify.sh", "--file", img, env=env)
            self.assertIn(";show-s01-d1;image;ok;", text(os.path.join(work, "check-log.csv")))

            # The read-back of a burned disc, with the image file standing in for the drive
            r = tool("verify.sh", "--disc", "show-s01-d1", img, env=env)
            self.assertIn("Result: ok", r.stdout)

            tool("file.sh", "show-s01-d1", env=env)
            filed = os.path.join(lib, "archive", "show-s01-d1", "show-s01-d1.img")
            self.assertEqual(os.path.getsize(filed), os.path.getsize(img))
            self.assertEqual(text(filed + ".sha256"), f"{sha}  show-s01-d1.img\n")
            self.assertIn("show-s01-d1;Show S01E01-E04;Blu-ray", text(os.path.join(lib, "existing.csv")))

            tool("file.sh", "show-s01-d1", env=dict(env, LAYOUT="title"))
            self.assertEqual(text(os.path.join(lib, "Show S01E01-E04.iso.sha256")), f"{sha}  Show S01E01-E04.iso\n")
            self.assertEqual(tool("inventory.py", "--file", inv, "get", "show-s01-d1", "filed_as").stdout.strip(), "Show S01E01-E04.iso")

            # A damaged image is found
            with open(img, "r+b") as f:
                f.seek(1024 * 1024)
                f.write(b"damage")
            r = tool("verify.sh", "--all", env=env, check=False)
            self.assertEqual(r.returncode, 1)
            self.assertIn("MISMATCH", r.stdout)


FAKES = {
    # The helpers ask the system for the drive the macOS way, on every system the tests run on
    "uname": "echo Darwin",
    "diskutil": 'echo "   Mount Point:   $DISC"; echo "   Disk Size:   1.0 MB ($(wc -c < "$DRIVE" | tr -d " ") Bytes)"',
    "makemkvcon": """
echo "$*" >> "$CALLS"
case "$*" in
  *disc:9999*) echo "DRV:0,2,999,12,\\"BD-RE\\",\\"\\",\\"/dev/rdisk9\\""; echo "DRV:1,2,999,12,\\"HD DVD\\",\\"FILM\\",\\"$DRIVE\\"" ;;
  *" info iso:"*) [ -n "${NO_ISO:-}" ] || printf 'TINFO:0,9,0,"0:12:00"\\nTINFO:3,9,0,"2:19:42"\\n' ;;
  *" info disc:1"*) printf 'TINFO:3,9,0,"2:19:42"\\n' ;;
  *" mkv "*) for out in "$@"; do :; done; echo film > "$out/title_t03.mkv"; echo 'MSG:5036,260,1,"Copy complete. 1 titles saved."' ;;
esac""",
    "ffprobe": 'case "$*" in *height*) echo "${LINES_OF_PICTURE:-1080}" ;; *) echo 8382.1 ;; esac',
    "ffmpeg": 'echo "Application provided invalid, non monotonically increasing dts" >&2',
}


@unittest.skipUnless(shutil.which("rsync"), "needs rsync")
class HdDvd(unittest.TestCase):
    """rip.sh, hd-dvd.sh, verify.sh and file.sh with a made-up disc; MakeMKV, ffmpeg and the drive are stand-ins."""

    def setUp(self):
        self.tmp = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.tmp)
        p = lambda *n: os.path.join(self.tmp, *n)
        for d in ("bin", "disc/HVDVD_TS", "library"):
            os.makedirs(p(d))
        for n, body in FAKES.items():
            with open(p("bin", n), "w") as f:
                f.write("#!/bin/bash\n" + body + "\n")
            os.chmod(p("bin", n), 0o755)
        with open(p("drive"), "wb") as f:
            f.write(os.urandom(3 * 1024 * 1024 + 2048))
        self.dir = p("work", "archive", "film-hddvd")
        self.env = {"PATH": p("bin") + os.pathsep + os.environ["PATH"], "DRIVE": p("drive"), "DISC": p("disc"), "CALLS": p("calls"),
                    "WORK_DIR": p("work"), "LIBRARY": p("library"), "MAKEMKVCON": p("bin", "makemkvcon")}
        self.inv = p("work", "existing.csv")

    def test_chain(self):
        tool("rip.sh", "film-hddvd", "Film: One (2006)", env=self.env)
        mkv, img = os.path.join(self.dir, "Film One (2006) HD DVD.mkv"), os.path.join(self.dir, "film-hddvd.img")
        self.assertTrue(os.path.exists(mkv))
        with open(img, "rb") as a, open(self.env["DRIVE"], "rb") as b:
            self.assertEqual(a.read(), b.read())
        # The longest title, taken from the image and not from the disc
        self.assertIn(f"mkv iso:{img} 3 ", text(self.env["CALLS"]))
        self.assertFalse(os.path.exists(os.path.join(self.dir, "mkv.part")))
        self.assertEqual(text(os.path.join(self.dir, "decode.log")), "")
        self.assertEqual(tool("inventory.py", "--file", self.inv, "get", "film-hddvd", "format").stdout.strip(), "HD DVD")

        self.assertIn("Film One (2006) HD DVD.mkv ok", tool("verify.sh", "--all", env=self.env).stdout)
        tool("file.sh", "film-hddvd", env=self.env)
        filed = os.path.join(self.env["LIBRARY"], "archive", "film-hddvd")
        self.assertEqual(sorted(os.listdir(filed)), ["Film One (2006) HD DVD.mkv", "Film One (2006) HD DVD.mkv.sha256"])
        tool("file.sh", "film-hddvd", env=dict(self.env, LAYOUT="title"))
        self.assertTrue(os.path.exists(os.path.join(self.env["LIBRARY"], "Film One (2006) HD DVD.mkv")))

        self.assertNotEqual(tool("hd-dvd.sh", "film-hddvd", env=self.env, check=False).returncode, 0)  # never overwrites
        # The raw image is enough to write the MKV again
        os.remove(mkv)
        tool("hd-dvd.sh", "film-hddvd", env=dict(self.env, DRIVE="/dev/null/none"))
        self.assertTrue(os.path.exists(mkv))
        with open(img, "r+b") as f:
            f.write(b"damage")
        r = tool("verify.sh", "film-hddvd", env=self.env, check=False)
        self.assertEqual(r.returncode, 1)
        self.assertIn("film-hddvd.img is damaged", r.stdout)

    def test_film_from_the_disc_if_the_image_does_not_open(self):
        tool("rip.sh", "film-hddvd", "Film (2006) HD DVD", env=dict(self.env, NO_ISO="1"))
        self.assertIn("mkv disc:1 3 ", text(self.env["CALLS"]))
        self.assertTrue(os.path.exists(os.path.join(self.dir, "Film (2006) HD DVD.mkv")))

    def test_wrong_side_and_wrong_picture(self):
        r = tool("rip.sh", "film-hddvd", env=dict(self.env, LINES_OF_PICTURE="480"), check=False)
        self.assertIn("not the HD film", r.stderr)
        os.rename(os.path.join(self.env["DISC"], "HVDVD_TS"), os.path.join(self.env["DISC"], "VIDEO_TS"))
        r = tool("hd-dvd.sh", "other", env=self.env, check=False)
        self.assertIn("Turn it over", r.stderr)


if __name__ == "__main__":
    unittest.main()
