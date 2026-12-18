#!/usr/bin/python3
# -*- coding: utf-8 -*-
"""Cut a log at its first 【分析摘要】 line.

Some log pipelines append an analysis block that starts with a 【分析摘要】 line.
Everything from that line on is generated text, not evidence, so the tools that
classify logs must not read it. Instead of asking every caller to remember the
marker, they pipe the log through this script.

Usage:
    strip_ai_section.py LOGFILE          # kept part goes to stdout
    cat LOG | strip_ai_section.py        # no file, or "-", reads stdin
    strip_ai_section.py --in-place LOG   # rewrite LOG with the kept part

One summary line goes to stderr and nothing else does, so stdout is byte for
byte the input prefix and a pipeline can consume it unchanged:

    with a marker:   truncated at line N: X -> Y lines
    without marker:  no marker: X lines

N is the 1-based number of the marker line, X the input line count, Y the kept
line count. The input is handled as bytes and written unchanged, so a log with
non UTF-8 bytes survives the round trip.

Exit status: 0 on success, 2 on a usage error or an unreadable input.
"""

import argparse
import sys

MARKER = "【分析摘要】".encode("utf-8")


def count_lines(data):
    return len(data.splitlines(keepends=True))


def strip_section(data):
    """Return (kept bytes, marker line number or 0)."""
    lines = data.splitlines(keepends=True)
    for index, line in enumerate(lines):
        if MARKER in line:
            return b"".join(lines[:index]), index + 1
    return data, 0


def main(argv):
    parser = argparse.ArgumentParser(
        description="Cut a log at its first 【分析摘要】 line."
    )
    parser.add_argument("logfile", nargs="?", default="-",
                        help="log file to read, '-' or omitted for stdin")
    parser.add_argument("--in-place", dest="in_place", action="store_true",
                        help="rewrite the log file with the kept part")
    args = parser.parse_args(argv[1:])

    if args.in_place and args.logfile == "-":
        sys.stderr.write("strip_ai_section: --in-place needs a log file, not stdin\n")
        return 2

    try:
        if args.logfile == "-":
            data = sys.stdin.buffer.read()
        else:
            with open(args.logfile, "rb") as handle:
                data = handle.read()
    except OSError as exc:
        sys.stderr.write("strip_ai_section: cannot read %s: %s\n" % (args.logfile, exc))
        return 2

    kept, marker_line = strip_section(data)
    total = count_lines(data)
    kept_lines = count_lines(kept)

    if args.in_place:
        if kept != data:
            try:
                with open(args.logfile, "wb") as handle:
                    handle.write(kept)
            except OSError as exc:
                sys.stderr.write("strip_ai_section: cannot write %s: %s\n"
                                 % (args.logfile, exc))
                return 2
    else:
        sys.stdout.buffer.write(kept)

    if marker_line:
        sys.stderr.write("truncated at line %d: %d -> %d lines\n"
                         % (marker_line, total, kept_lines))
    else:
        sys.stderr.write("no marker: %d lines\n" % total)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
