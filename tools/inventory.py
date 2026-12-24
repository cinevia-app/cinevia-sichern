#!/usr/bin/env python3
"""Read and write the inventory of your backups (existing.csv).

One line per disc, semicolon-separated. The columns short_name, title, format and sha256
are the ones the Cinevia server reads when it finds existing.csv in a source folder or in
the folder above it; the other columns are for you and for the tools here.

    inventory.py --file existing.csv set the-matrix title "The Matrix (1999)" format Blu-ray
    inventory.py --file existing.csv get the-matrix sha256
    inventory.py --file existing.csv list
"""
import argparse
import csv
import os
import sys
import tempfile

try:
    import fcntl
except ImportError:  # not on Windows; the tools target macOS and Linux
    fcntl = None

COLUMNS = ["short_name", "title", "format", "backed_up_on", "image_gb", "image_sectors", "target_medium",
           "sha256", "burned_on", "checked_on", "check_result", "filed_on", "filed_as"]


def read(path):
    if not os.path.exists(path):
        return [list(COLUMNS)]
    with open(path, encoding="utf-8-sig", newline="") as f:
        rows = [r for r in csv.reader(f, delimiter=";") if r]
    if not rows:
        return [list(COLUMNS)]
    if "short_name" not in rows[0]:
        sys.exit(f"{path}: the first line must name the columns and contain short_name")
    return rows


def write(path, rows):
    folder = os.path.dirname(os.path.abspath(path))
    os.makedirs(folder, exist_ok=True)
    fd, tmp = tempfile.mkstemp(dir=folder, prefix=".existing-", suffix=".tmp")
    with os.fdopen(fd, "w", encoding="utf-8", newline="") as f:
        csv.writer(f, delimiter=";", lineterminator="\n").writerows(rows)
    os.chmod(tmp, 0o644)
    os.replace(tmp, path)


def column(rows, name, create=False):
    head = rows[0]
    if name not in head:
        if not create or name not in COLUMNS:
            sys.exit(f"unknown column {name}; known: {', '.join(COLUMNS)}")
        head.append(name)
    return head.index(name)


def line(rows, short_name):
    key = column(rows, "short_name")
    for r in rows[1:]:
        if len(r) > key and r[key] == short_name:
            return r
    return None


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--file", default="existing.csv", help="path of the inventory (default: existing.csv)")
    sub = p.add_subparsers(dest="command", required=True)
    g = sub.add_parser("get", help="print one value (empty line if there is none)")
    g.add_argument("short_name")
    g.add_argument("column")
    s = sub.add_parser("set", help="set one or more values; creates the file and the line if needed")
    s.add_argument("short_name")
    s.add_argument("pairs", nargs="+", metavar="column value")
    sub.add_parser("list", help="print short name, format and title of every line")
    a = p.parse_args()

    if a.command == "set":
        if len(a.pairs) % 2:
            sys.exit("set needs pairs of column and value")
        folder = os.path.dirname(os.path.abspath(a.file))
        os.makedirs(folder, exist_ok=True)
        # Several tools may write at the same time (reading one disc while another uploads).
        with open(a.file + ".lock", "w") as lock:
            if fcntl:
                fcntl.flock(lock, fcntl.LOCK_EX)
            rows = read(a.file)
            r = line(rows, a.short_name)
            if r is None:
                r = [""] * len(rows[0])
                r[column(rows, "short_name")] = a.short_name
                rows.append(r)
            for name, value in zip(a.pairs[0::2], a.pairs[1::2]):
                i = column(rows, name, create=True)
                r.extend([""] * (len(rows[0]) - len(r)))
                r[i] = value
            write(a.file, rows)
        return
    rows = read(a.file)
    if a.command == "get":
        i = column(rows, a.column)
        r = line(rows, a.short_name)
        print(r[i] if r and len(r) > i else "")
    else:
        k, f, t = column(rows, "short_name"), column(rows, "format", True), column(rows, "title", True)
        for r in rows[1:]:
            r = r + [""] * (len(rows[0]) - len(r))
            print(f"{r[k]:30s} {r[f]:8s} {r[t]}")


if __name__ == "__main__":
    main()
