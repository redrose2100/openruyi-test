#!/usr/bin/env python3

# Copyright (c) 2026. openRuyi contributors. ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.

# #############################################################################
# @Desc   : Generate the file-capability baseline for BH-09 from the repository
#           itself, instead of from a running machine.
#
#           Why from the repository: RPM records FILECAPS (header tag 5010) for
#           every packaged file at build time, whoever set the capability
#           (%caps in %files, an upstream CMake/Makefile setcap, or a %post
#           setcap). Reading the repository therefore sees strictly more than
#           reading SPECS `%caps` lines and strictly more than `getcap -r /`
#           on one machine (that only sees installed packages).
#
#           Only the RPM header is fetched (HTTP Range), never the payload, so
#           this runs without root, without rpm/dnf installed, and without
#           downloading the repository.
#
# 用法 :
#   python3 gen_caps_baseline.py --repo https://repo.build.openruyi.cn/openruyi/riscv64 \
#                                --out baseline/caps-<repoRevision>.txt
#
# 输出格式（tab 分隔，`---` 之后是数据行）:
#   path<TAB>caps<TAB>package
#
# 头字段 :
#   repo_url / repo_revision / repo_revision_time / scanned_at /
#   rpms_scanned / rpms_read / rpms_skipped / entries
#   每个取头失败的 RPM 另起一行 `skipped=<原因><TAB><url>`，不静默丢弃。
#
# 纪律 :
#   * 基线必须与被测仓库同源：repo_revision 变化 => 基线必须重新生成。缺
#     repo_revision 的基线文件一律按"基线不可用"处理（BH-09 判红）。
#   * 比对前规范化：cap 名排序、`+` 归一成 `=`、flags 按字母序比较，
#     否则 RPM 的 `cap_setgid,cap_setuid=ep` 与 spec 的
#     `cap_setuid,cap_setgid+pe` 会被误判成不同。
# #############################################################################

import argparse
import datetime
import gzip
import re
import struct
import sys
import time
import urllib.error
import urllib.request
from concurrent.futures import ThreadPoolExecutor, as_completed

RPM_MAGIC = b"\x8e\xad\xe8"

TAG_NAME = 1000
TAG_DIRINDEXES = 1116
TAG_BASENAMES = 1117
TAG_DIRNAMES = 1118
TAG_FILECAPS = 5010

HEADER_SIZES = (262144, 1048576, 4194304, 16777216, 67108864)


def parse_header(buf, off):
    """Parse one RPM header at `off`. Returns (index, data, end) or None if truncated."""
    if len(buf) < off + 16:
        return None
    if buf[off:off + 3] != RPM_MAGIC:
        raise ValueError("bad RPM header magic at offset %d" % off)
    nindex, hsize = struct.unpack(">II", buf[off + 8:off + 16])
    need = off + 16 + 16 * nindex + hsize
    if len(buf) < need:
        return None
    index = {}
    pos = off + 16
    for _ in range(nindex):
        tag, typ, offset, count = struct.unpack(">IIII", buf[pos:pos + 16])
        pos += 16
        index[tag] = (typ, offset, count)
    return index, buf[off + 16 + 16 * nindex:need], need


def string_array(data, offset, count):
    out = []
    pos = offset
    for _ in range(count):
        end = data.index(b"\0", pos)
        out.append(data[pos:end].decode("utf-8", "replace"))
        pos = end + 1
    return out


def parse_rpm(buf):
    """Return (package_name, [(path, caps), ...]) or None when the header is truncated."""
    sig = parse_header(buf, 96)                      # signature header
    if sig is None:
        return None
    end = (sig[2] + 7) & ~7
    main = parse_header(buf, end)                    # main header
    if main is None:
        return None
    index, data, _ = main
    if TAG_NAME not in index:
        return None
    _, off, _ = index[TAG_NAME]
    name = data[off:data.index(b"\0", off)].decode("utf-8", "replace")

    if TAG_FILECAPS not in index:
        return name, []

    caps = string_array(data, index[TAG_FILECAPS][1], index[TAG_FILECAPS][2])
    dirnames = string_array(data, index[TAG_DIRNAMES][1], index[TAG_DIRNAMES][2])
    basenames = string_array(data, index[TAG_BASENAMES][1], index[TAG_BASENAMES][2])
    _, off, count = index[TAG_DIRINDEXES]
    dirindex = list(struct.unpack(">%dI" % count, data[off:off + 4 * count]))

    rows = []
    for i, cap in enumerate(caps):
        if not cap:
            continue
        rows.append((dirnames[dirindex[i]] + basenames[i], cap))
    return name, rows


def fetch_head(url, size, timeout=120):
    req = urllib.request.Request(url, headers={"Range": "bytes=0-%d" % (size - 1)})
    with urllib.request.urlopen(req, timeout=timeout) as resp:
        return resp.read()


def scan_one(base, href, attempts=3):
    url = base.rstrip("/") + "/" + href
    last = None
    for attempt in range(attempts):
        for size in HEADER_SIZES:
            try:
                buf = fetch_head(url, size)
            except urllib.error.HTTPError as exc:
                last = "HTTP %s" % exc.code
                break
            except Exception as exc:                 # transient TLS/EOF/read errors
                last = "%s: %s" % (type(exc).__name__, exc)
                break
            try:
                parsed = parse_rpm(buf)
            except Exception as exc:
                return "ERR", url, "parse: %s" % exc, None
            if parsed is not None:
                return "OK", url, parsed[0], parsed[1]
        time.sleep(1 + attempt * 2)
    return "ERR", url, last or "header larger than %d bytes" % HEADER_SIZES[-1], None


def load_targets(base, arch):
    repomd = urllib.request.urlopen(base.rstrip("/") + "/repodata/repomd.xml", timeout=120).read().decode()
    revision = re.search(r"<revision>(\d+)</revision>", repomd).group(1)
    primary = re.search(r'type="primary".*?href="([^"]+)"', repomd, re.S).group(1)
    raw = urllib.request.urlopen(base.rstrip("/") + "/" + primary, timeout=600).read()
    data = gzip.decompress(raw).decode("utf-8", "replace")

    targets = []
    for block in re.findall(r'<package type="rpm">(.*?)</package>', data, re.S):
        name = re.search(r"<name>(.*?)</name>", block).group(1)
        if "-debuginfo" in name or name.endswith("-debugsource"):
            continue                                 # never carry FILECAPS
        archs = re.findall(r"<arch>(.*?)</arch>", block)
        if arch != "all" and arch not in archs:
            continue
        href = re.search(r'href="([^"]+\.rpm)"', block)
        if href:
            targets.append(href.group(1))
    return revision, targets


def main(argv=None):
    ap = argparse.ArgumentParser(description="Generate the BH-09 file-capability baseline from an RPM repository.")
    ap.add_argument("--repo", required=True, help="repository base URL (the directory holding repodata/)")
    ap.add_argument("--out", required=True, help="baseline file to write")
    ap.add_argument("--arch", default="all", help="riscv64, noarch, or all (default: all)")
    ap.add_argument("--workers", type=int, default=24)
    args = ap.parse_args(argv)

    revision, targets = load_targets(args.repo, args.arch)
    print("repo_revision=%s targets=%d arch=%s" % (revision, len(targets), args.arch), flush=True)

    rows = []
    skipped = []
    read = 0
    started = time.time()
    with ThreadPoolExecutor(max_workers=args.workers) as pool:
        futures = {pool.submit(scan_one, args.repo, href): href for href in targets}
        done = 0
        for fut in as_completed(futures):
            done += 1
            status, url, name, caps = fut.result()
            if status == "ERR":
                skipped.append((url, name))
            else:
                read += 1
                for path, cap in caps or []:
                    rows.append((path, cap, name))
            if done % 500 == 0:
                print("%d/%d read=%d entries=%d skipped=%d %.0fs"
                      % (done, len(targets), read, len(rows), len(skipped), time.time() - started),
                      flush=True)

    rows.sort()
    with open(args.out, "w", encoding="utf-8", newline="\n") as fh:
        fh.write("repo_url=%s\n" % args.repo)
        fh.write("repo_revision=%s\n" % revision)
        fh.write("repo_revision_time=%s\n"
                 % datetime.datetime.fromtimestamp(int(revision)).astimezone().strftime("%Y-%m-%dT%H:%M:%S%z"))
        fh.write("scanned_at=%s\n" % datetime.datetime.now().astimezone().strftime("%Y-%m-%dT%H:%M:%S%z"))
        fh.write("arch=%s\n" % args.arch)
        fh.write("rpms_scanned=%d\n" % len(targets))
        fh.write("rpms_read=%d\n" % read)
        fh.write("rpms_skipped=%d\n" % len(skipped))
        fh.write("entries=%d\n" % len(rows))
        for url, reason in skipped:
            fh.write("skipped=%s\t%s\n" % (reason, url))
        fh.write("---\n")
        for path, cap, name in rows:
            fh.write("%s\t%s\t%s\n" % (path, cap, name))

    print("wrote %s  rpms_scanned=%d rpms_read=%d rpms_skipped=%d entries=%d"
          % (args.out, len(targets), read, len(skipped), len(rows)))
    # A skipped RPM means an unknown number of capabilities may be missing from
    # the baseline, which silently weakens every later assertion, so fail loudly.
    return 1 if skipped else 0


if __name__ == "__main__":
    sys.exit(main())
