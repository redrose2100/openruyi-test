#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
 Copyright (c) 2026. openRuyi contributors. ALL rights reserved.
 This program is licensed under Mulan PSL v2.
 You can use it according to the terms and conditions of the Mulan PSL v2.
          http://license.coscl.org.cn/MulanPSL2
 THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
 EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
 MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
 See the Mulan PSL v2 for more details.

 @Desc : 从 riscv64 repodata 派生包清单，并生成「每包一套」的三件套用例。

用法：
  python3 gen_pkg_cases.py --repo <repodata url 或本地 repodata 目录> --out .
  python3 gen_pkg_cases.py --check
  python3 gen_pkg_cases.py --diff <旧清单>

--repo 接受三种写法：repomd.xml 的 URL、`.../repodata` 目录 URL、仓库根 URL；
也接受本地路径（指向 repomd.xml 或 repodata 目录），便于离线复核。

生成是幂等的：不写运行时刻，pkglist 头部的 `generated-at` 取 repomd revision
的时间戳（UTC）。同一条命令对同一个 repo revision 连跑两次，输出逐字节相同。
"""

import argparse
import gzip
import hashlib
import json
import os
import re
import sys
import time
import urllib.parse
import urllib.request
import xml.etree.ElementTree as ET
from pathlib import Path

CASE_DIR_REL = "testcases/function-test/packages"
SUITE_DIR_REL = "suite2cases/function-test/packages"
PKGLIST_REL = "gen/pkglist-t2.txt"
# 首批 200 套已在 os 分支入库，扩批不替换它们：TIER1_SIZE 之前的顺序由原有
# 排序决定，新加的包一律排在它们之后。BATCH_SIZE 是扩批后的总量。
TIER1_SIZE = 200
BATCH_SIZE = 1000
COMMON_BONUS = 10000

# 平台以 suite2cases 树内的 json 文件名当套件身份，包名直接当套件名会与
# behavior/matrix 的固定套名（kernel、quota 等）在扩批后静默撞车，所以套件统一加前缀。
SUITE_PREFIX = "pkg-"

# 重包标记：安装体积是 600s 预算的主要风险，标出来便于回溯，不改断言。
HEAVY_SIZE_BYTES = 100 * 1024 * 1024
HEAVY_NAME_PREFIXES = ("qt6-", "python-torch", "rocm-", "linux-firmware", "texlive")

COMMON_TOOLS = (
    "bash", "coreutils", "systemd", "util-linux", "grep", "sed", "gawk",
    "tar", "gzip", "xz", "bzip2", "zstd", "less", "vim", "nano", "curl",
    "git", "openssh", "openssh-clients", "openssh-server", "iproute2",
    "iputils", "bind-utils", "rpm", "dnf5", "tzdata", "ca-certificates",
    "sudo", "findutils", "diffutils", "make", "gcc", "python3", "perl",
    "rsync", "file", "which", "man-db", "hostname", "pciutils", "usbutils",
    "lsof", "strace", "tcpdump", "nmap", "tree", "jq", "procps", "wget2",
    "shadow", "kmod", "systemd-udev", "bash-completion", "openssl",
)

# 首批不测的包：调试符号 / 源码 / 开发与静态库 / 纯文档 / 翻译包。
EXCLUDE_RE = re.compile(
    r"-(debuginfo|debugsource|src|source|devel|static|doc|docs|documentation"
    r"|man-pages|manual|help|html|pdf|texinfo|langpack-[a-z0-9-]+)$"
)

# 构建期制品的 provides 前缀：crate(...) 是 Rust 源码包，go(...) 是 Go 源码包。
# openRuyi 给它们单独起名（如 rust-libc-0.2），名字里没有 -devel，但性质与
# -devel 相同：只被别的包在构建期依赖，装到目标机上没有任何可测行为。
BUILD_ONLY_PREFIXES = ("crate(", "go(")

# 扩批（200 -> 1000）新增的排除对象：字体包、图标主题、文档数据、纯元包、
# 构建期宏包、内核模块源码包。这些装上也没有可测行为，占套件名额没有意义。
# 首批 200 个经验证不命中这里的任何模式，所以排除只作用于扩批段。
EXT_EXCLUDE_RE = re.compile(
    r"^(fonts?-|font-|texlive-fonts|docbook-|kiwi-systemdeps-)"
    r"|-fonts$|-icon-theme$|-icons$|-rpm-macros$|-dkms$"
    r"|^python-[a-z0-9_.-]+\+[a-z0-9+_.-]+$"
    r"|^(hicolor-icon-theme|breeze|breeze-decoration)$"
    r"|^(setup|filesystem|basesystem|rootfiles|openruyi-release"
    r"|openruyi-systemd-default-preset)$"
)

# 扩批提权前缀：服务类、容器与虚拟化、存储与文件系统工具、语言运行时。
# 这四类被依赖次数天然极低（podman 2、nfs-utils 1），只按依赖数排序会被
# 上千个库挤出 1000，所以在扩批段（第 TIER1_SIZE 个之后）把它们按前缀提到前面。
# 首批 200 个不参与提权，顺序与内容都不变。
EXTEND_PRIORITY_PREFIXES = (
    # 容器与虚拟化
    "podman", "buildah", "skopeo", "containerd", "runc", "crun", "conmon",
    "netavark", "slirp4netns", "fuse-overlayfs", "cri-tools", "kata-",
    "docker", "libvirt", "qemu-", "lxc", "umoci", "ostree",
    # 存储与文件系统工具
    "lvm2", "mdadm", "xfsprogs", "xfsdump", "btrfs-progs", "e2fsprogs",
    "dosfstools", "exfatprogs", "ntfs-3g", "nfs-utils", "nfs4-acl-tools",
    "multipath-tools", "nvme-cli", "udisks2", "zfs", "squashfs-tools",
    "lzop", "device-mapper", "cryptsetup", "parted", "glusterfs", "ceph",
    "smartmontools", "hdparm", "quota", "gfs2-utils", "fuse3",
    # 服务类
    "nginx", "httpd", "postgresql", "mariadb", "redis", "haproxy",
    "keepalived", "dnsmasq", "unbound", "bind", "rsyslog", "cronie",
    "tuned", "firewalld", "nftables", "iptables", "ipset", "openvswitch",
    "NetworkManager", "wpa_supplicant", "memcached", "etcd", "chrony",
    "audit", "vsftpd", "tftp", "dhcp", "strongswan", "openvpn",
    "wireguard-tools", "ipvsadm", "net-snmp", "pcp",
    # 语言运行时
    "lua", "luajit", "ruby", "php", "nodejs", "npm", "openjdk", "golang",
    "rust", "tcl", "guile", "julia", "mono", "erlang", "elixir", "ghc",
)

CASE_NAMES = ("test_pkgcheck_install", "test_pkgcheck_entries", "test_pkgcheck_conf")

LICENSE_HEADER = """\
# Copyright (c) 2026. openRuyi contributors. ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.
"""

CASE_TMPL = """\
#!/usr/bin/bash

{license}
# #############################################
# @Author    :   openruyi-autotest
# @Contact   :   openruyi@osssc.ac.cn
# @License   :   Mulan PSL v2
# @Desc      :   {desc}
# #############################################

source "${{OET_PATH}}/libs/locallibs/common_lib.sh"
source "${{OET_PATH}}/testcases/function-test/packages/lib/pkgcheck.sh"

EXECUTE_T=600
PKG="{pkg}"

function pre_test() {{
    LOG_INFO "Start to prepare the test environment."
    pkgcheck_init
    LOG_INFO "End to prepare the test environment."
}}

function run_test() {{
    LOG_INFO "Start to run test."
    {call}
    LOG_INFO "End to run test."
    return 0
}}

function post_test() {{
    LOG_INFO "Start to restore the test environment."
    pkgcheck_cleanup
    LOG_INFO "End to restore the test environment."
}}

main "$@"
"""

CASE_DEFS = {
    "test_pkgcheck_install": (
        "包级检查 {pkg}: dnf install 成功 / rpm -V 干净 / dnf remove 后文件消失",
        'install_pkg "${PKG}"',
    ),
    "test_pkgcheck_entries": (
        "包级检查 {pkg}: rpm 可执行文件存在可执行且 --version/--help 返回 0",
        'check_entries "${PKG}"',
    ),
    "test_pkgcheck_conf": (
        "包级检查 {pkg}: 配置文件存在可读 / 包内 systemd unit 可 start 且 active",
        'check_conf "${PKG}"',
    ),
}

REPO_NS = "http://linux.duke.edu/metadata/repo"
COMMON_NS = "http://linux.duke.edu/metadata/common"
RPM_NS = "http://linux.duke.edu/metadata/rpm"


def die(message):
    sys.stderr.write("error: %s\n" % message)
    sys.exit(2)


def fetch_bytes(url):
    """读取 URL 或本地路径；本地路径也用于离线复核。"""
    parsed = urllib.parse.urlparse(url)
    if parsed.scheme in ("http", "https", "file"):
        with urllib.request.urlopen(url, timeout=120) as handle:
            return handle.read()
    path = Path(url)
    if path.is_file():
        return path.read_bytes()
    die("not a URL and not a file: %s" % url)


def to_repomd_url(repo):
    """把 --repo 的三种写法归一成 repomd.xml 的位置。"""
    text = repo.strip()
    if not text:
        die("--repo is empty")
    path = Path(text)
    if "://" not in text and path.exists():
        if path.is_dir():
            return (path / "repomd.xml").as_uri()
        return path.as_uri()
    text = text.rstrip("/")
    if text.endswith("/repomd.xml"):
        return text
    if text.endswith("/repodata"):
        return text + "/repomd.xml"
    return text + "/repodata/repomd.xml"


def load_repomd(repo):
    repomd_url = to_repomd_url(repo)
    raw = fetch_bytes(repomd_url)
    try:
        root = ET.fromstring(raw)
    except ET.ParseError as exc:
        die("cannot parse repomd.xml (%s): %s" % (repomd_url, exc))

    revision = ""
    node = root.find("{%s}revision" % REPO_NS)
    if node is not None and node.text:
        revision = node.text.strip()

    primary = None
    for data in root.findall("{%s}data" % REPO_NS):
        if data.get("type") != "primary":
            continue
        location = data.find("{%s}location" % REPO_NS)
        checksum = data.find("{%s}checksum" % REPO_NS)
        if location is None or not location.get("href"):
            die("repomd.xml has a primary entry without location")
        primary = {
            "href": location.get("href"),
            "checksum_type": checksum.get("type") if checksum is not None else "",
            "checksum": (checksum.text or "").strip() if checksum is not None else "",
        }
        break
    if primary is None:
        die("repomd.xml has no primary metadata")

    # repomd.xml 位于 <repo>/repodata/repomd.xml，primary 的 href 相对仓库根。
    base = repomd_url
    for _ in range(2):
        base = base.rsplit("/", 1)[0]
    return {
        "repomd_url": repomd_url,
        "revision": revision,
        "primary_url": base + "/" + primary["href"].lstrip("/"),
        "primary_checksum_type": primary["checksum_type"],
        "primary_checksum": primary["checksum"],
    }


def load_primary(meta):
    raw = fetch_bytes(meta["primary_url"])
    if meta["primary_checksum_type"] == "sha256":
        digest = hashlib.sha256(raw).hexdigest()
        if digest != meta["primary_checksum"]:
            die("primary metadata sha256 mismatch: expected %s, got %s"
                % (meta["primary_checksum"], digest))
    if raw[:2] == b"\x1f\x8b":
        raw = gzip.decompress(raw)
    try:
        root = ET.fromstring(raw)
    except ET.ParseError as exc:
        die("cannot parse primary metadata: %s" % exc)

    packages = {}
    for node in root.findall("{%s}package" % COMMON_NS):
        name_node = node.find("{%s}name" % COMMON_NS)
        arch_node = node.find("{%s}arch" % COMMON_NS)
        if name_node is None or arch_node is None:
            continue
        name = (name_node.text or "").strip()
        arch = (arch_node.text or "").strip()
        if not name or arch not in ("riscv64", "noarch"):
            continue
        size = 0
        size_node = node.find("{%s}size" % COMMON_NS)
        if size_node is not None and (size_node.get("package") or "").isdigit():
            size = int(size_node.get("package"))
        provides = set()
        requires = []
        obsoletes = set()
        fmt = node.find("{%s}format" % COMMON_NS)
        if fmt is not None:
            node_provides = fmt.find("{%s}provides" % RPM_NS)
            if node_provides is not None:
                for entry in node_provides.findall("{%s}entry" % RPM_NS):
                    cap = entry.get("name")
                    if cap:
                        provides.add(cap)
            node_requires = fmt.find("{%s}requires" % RPM_NS)
            if node_requires is not None:
                for entry in node_requires.findall("{%s}entry" % RPM_NS):
                    cap = entry.get("name")
                    if cap:
                        requires.append(cap)
            node_obsoletes = fmt.find("{%s}obsoletes" % RPM_NS)
            if node_obsoletes is not None:
                for entry in node_obsoletes.findall("{%s}entry" % RPM_NS):
                    cap = entry.get("name")
                    if cap:
                        obsoletes.add(cap)
        packages[name] = {
            "arch": arch,
            "size": size,
            "provides": provides,
            "requires": requires,
            "obsoletes": obsoletes,
        }
    if not packages:
        die("primary metadata contains no riscv64/noarch package")
    return packages


def dependent_ranking(packages):
    """被依赖次数（按 provides 能力解析）+ 常用工具集加成；同分按名字升序。

    候选集只用首批的过滤条件：被依赖次数是按候选集内的 Requires 边数的，
    少一个候选就会改掉别人的依赖数，进而改掉首批 200 个的顺序。扩批新增的
    排除（EXT_EXCLUDE_RE）只作用在 TIER1_SIZE 之后的段。
    """
    candidates = {}
    for name, info in packages.items():
        if EXCLUDE_RE.search(name):
            continue
        if any(cap.startswith(BUILD_ONLY_PREFIXES) for cap in info["provides"]):
            continue
        candidates[name] = info

    cap2pkg = {}
    for name, info in candidates.items():
        cap2pkg.setdefault(name, set()).add(name)
        for cap in info["provides"]:
            cap2pkg.setdefault(cap, set()).add(name)

    dependents = {name: 0 for name in candidates}
    for src, info in candidates.items():
        for cap in info["requires"]:
            for target in cap2pkg.get(cap, ()):
                if target != src:
                    dependents[target] += 1

    common = set(COMMON_TOOLS)
    scored = []
    for name in candidates:
        bonus = COMMON_BONUS if name in common else 0
        scored.append((-(dependents[name] + bonus), -(dependents[name]), name))
    scored.sort()

    selected = []
    seen_lower = set()
    for _neg, _dep, name in scored:
        lowered = name.lower()
        if lowered in seen_lower:
            continue
        seen_lower.add(lowered)
        selected.append(name)
    return selected


def rank_packages(packages):
    """前 TIER1_SIZE 个沿用原有排序（不替换），其余先提权再按依赖数，同分按名字升序。"""
    ranked = dependent_ranking(packages)
    head = ranked[:TIER1_SIZE]
    tail = [name for name in ranked[TIER1_SIZE:] if not EXT_EXCLUDE_RE.search(name)]
    if len(head) + len(tail) < BATCH_SIZE:
        die("only %d packages survived the filters, need %d"
            % (len(head) + len(tail), BATCH_SIZE))
    preferred = [name for name in tail if name.startswith(EXTEND_PRIORITY_PREFIXES)]
    others = [name for name in tail if not name.startswith(EXTEND_PRIORITY_PREFIXES)]
    return (head + preferred + others)[:BATCH_SIZE]


def heavy_packages(names, packages):
    """按包体积与已知重包族标 heavy；生成与 --check 从 pkglist 头部复现。"""
    heavy = set()
    for name in names:
        info = packages.get(name, {})
        if info.get("size", 0) >= HEAVY_SIZE_BYTES:
            heavy.add(name)
        elif name.startswith(HEAVY_NAME_PREFIXES):
            heavy.add(name)
    return heavy


def suite_file(pkg):
    return SUITE_PREFIX + pkg + ".json"


def generated_at(revision):
    """repomd revision 是 Unix 时间戳；没有就退化到固定的 1970（仍保持幂等）。"""
    try:
        stamp = int(revision)
    except (TypeError, ValueError):
        stamp = 0
    return time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(stamp))


def render_pkglist(meta, names, heavy=()):
    heavy = set(heavy)
    lines = [
        "# packages package list（套件名 %s<包名>，目录用包名）" % SUITE_PREFIX,
        "# 由 gen/gen_pkg_cases.py 生成，勿手改；--check 会逐字节比对。",
        "# repo: %s" % meta["repomd_url"],
        "# repo-revision: %s" % meta.get("revision", ""),
        "# generated-at: %s (UTC，取自 repomd revision；不写运行时刻以保证幂等)"
        % generated_at(meta.get("revision", "")),
        "# arch: riscv64,noarch",
        "# excluded: name 命中 %s；或 provides 以 crate(/go( 开头（构建期制品）"
        % EXCLUDE_RE.pattern,
        "# extend-excluded: name 命中 %s（字体/图标主题/文档数据/纯元包/构建期宏包）"
        % EXT_EXCLUDE_RE.pattern,
        "# extend-priority: 服务类、容器与虚拟化、存储与文件系统工具、语言运行时的名字前缀，"
        "只对扩批段提权",
        "# score: 常用工具集 +%d，其余按被依赖次数降序；前 %d 个沿用首批顺序，"
        "扩批段先提权后按依赖数；同分按名字升序" % (COMMON_BONUS, TIER1_SIZE),
        "# heavy: %s" % " ".join(name for name in names if name in heavy),
        "# count: %d" % len(names),
    ]
    lines.extend(names)
    return "\n".join(lines) + "\n"


def parse_pkglist(text):
    meta = {}
    names = []
    for line in text.splitlines():
        if not line.strip():
            continue
        if line.startswith("#"):
            body = line[1:].strip()
            if ":" in body:
                key, value = body.split(":", 1)
                key = key.strip()
                value = value.strip()
                if key in ("repo", "repo-revision", "generated-at", "arch",
                           "excluded", "score", "heavy", "count"):
                    meta[key] = value.split(" ", 1)[0] if key == "generated-at" else value
            continue
        names.append(line.strip())
    if not names:
        die("package list has no package names")
    count = meta.get("count")
    if count is not None and count.isdigit() and int(count) != len(names):
        die("package list count mismatch: header=%s actual=%d" % (count, len(names)))
    return meta, names


def suite_json(pkg, heavy=False):
    data = {
        "path": "$OET_PATH/%s/%s" % (CASE_DIR_REL, pkg),
        "machine type": "kvm",
        "machine num": 1,
    }
    if heavy:
        data["heavy"] = 1
    data["cases"] = [{"name": name} for name in CASE_NAMES]
    return json.dumps(data, indent=4) + "\n"


def case_script(pkg, case_name):
    desc_tmpl, call = CASE_DEFS[case_name]
    return CASE_TMPL.format(
        license=LICENSE_HEADER,
        desc=desc_tmpl.format(pkg=pkg),
        pkg=pkg,
        call=call,
    )


def find_repo_root(start):
    current = Path(start).resolve()
    for candidate in [current] + list(current.parents):
        if (candidate / "suite2cases").is_dir() or (candidate / ".git").exists():
            return candidate
    return None


def resolve_paths(out, suite_dir):
    out_dir = Path(out)
    if suite_dir:
        return out_dir, Path(suite_dir)
    root = find_repo_root(out_dir)
    if root is None:
        die("cannot locate the repo root from %s; pass --suite-dir" % out_dir)
    return out_dir, root / SUITE_DIR_REL


def normalize_newlines(data):
    return data.replace(b"\r\n", b"\n")


def write_text(path, text):
    path.parent.mkdir(parents=True, exist_ok=True)
    with open(path, "wb") as handle:
        handle.write(text.encode("utf-8"))


def write_generated(out_dir, suite_dir, meta, names, heavy=()):
    pkglist_path = out_dir / PKGLIST_REL
    write_text(pkglist_path, render_pkglist(meta, names, heavy))
    heavy = set(heavy)

    case_dir = out_dir
    suite_path = suite_dir
    suite_path.mkdir(parents=True, exist_ok=True)

    wanted = set(names)
    for pkg in names:
        write_text(case_dir / pkg / "test_pkgcheck_install.sh",
                   case_script(pkg, "test_pkgcheck_install"))
        write_text(case_dir / pkg / "test_pkgcheck_entries.sh",
                   case_script(pkg, "test_pkgcheck_entries"))
        write_text(case_dir / pkg / "test_pkgcheck_conf.sh",
                   case_script(pkg, "test_pkgcheck_conf"))
        write_text(suite_path / suite_file(pkg), suite_json(pkg, pkg in heavy))

    # 与清单同步：清掉上一批遗留的包目录与套件 json（gen/lib 不是包名）。
    keep = {"gen", "lib"}
    for entry in sorted(case_dir.iterdir()):
        if not entry.is_dir() or entry.name in keep or entry.name in wanted:
            continue
        for stale in entry.iterdir():
            stale.unlink()
        entry.rmdir()
    for entry in sorted(suite_path.glob("*.json")):
        if not entry.stem.startswith(SUITE_PREFIX):
            continue
        if entry.stem[len(SUITE_PREFIX):] not in wanted:
            entry.unlink()


def generate(repo, out, suite_dir):
    meta = load_repomd(repo)
    packages = load_primary(meta)
    names = rank_packages(packages)
    heavy = heavy_packages(names, packages)
    out_dir, suite_path = resolve_paths(out, suite_dir)
    write_generated(out_dir, suite_path, meta, names, heavy)
    print("generated %d package(s); repo revision %s" % (len(names), meta.get("revision", "")))
    return 0


def compare_file(path, expected_text, errors):
    if not path.is_file():
        errors.append("missing: %s" % path)
        return
    actual = normalize_newlines(path.read_bytes())
    expected = expected_text.encode("utf-8")
    if actual != expected:
        errors.append("differs: %s" % path)


def check(out, suite_dir):
    out_dir, suite_path = resolve_paths(out, suite_dir)
    pkglist_path = out_dir / PKGLIST_REL
    if not pkglist_path.is_file():
        die("package list not found: %s" % pkglist_path)

    raw = pkglist_path.read_text(encoding="utf-8")
    meta, names = parse_pkglist(raw)
    meta.setdefault("repomd_url", meta.get("repo", ""))
    heavy = set(meta.get("heavy", "").split())
    errors = []

    rendered = render_pkglist(
        {"repomd_url": meta.get("repo", ""), "revision": meta.get("repo-revision", "")},
        names,
        heavy,
    )
    if normalize_newlines(raw.encode("utf-8")) != rendered.encode("utf-8"):
        errors.append("differs: %s (header or ordering is not canonical)" % pkglist_path)

    wanted = set(names)
    keep = {"gen", "lib"}
    for pkg in names:
        for case_name in CASE_NAMES:
            compare_file(out_dir / pkg / (case_name + ".sh"),
                         case_script(pkg, case_name), errors)
        compare_file(suite_path / suite_file(pkg), suite_json(pkg, pkg in heavy), errors)

    if out_dir.is_dir():
        for entry in sorted(out_dir.iterdir()):
            if entry.is_dir() and entry.name not in keep and entry.name not in wanted:
                errors.append("orphan: %s" % entry)
    if suite_path.is_dir():
        for entry in sorted(suite_path.glob("*.json")):
            if not entry.stem.startswith(SUITE_PREFIX):
                errors.append("stray suite (no %s prefix): %s" % (SUITE_PREFIX, entry))
                continue
            if entry.stem[len(SUITE_PREFIX):] not in wanted:
                errors.append("orphan: %s" % entry)

    if errors:
        for one in errors:
            sys.stderr.write("error: %s\n" % one)
        print("check failed: %d difference(s)" % len(errors))
        return 1
    print("check ok: %d package(s), %d case script(s), %d suite json(s)"
          % (len(names), len(names) * len(CASE_NAMES), len(names)))
    return 0


def detect_renames(removed, added, repo):
    """从 Obsoletes/Provides 推断改名；拿不到元数据时按新增/删除如实报告。"""
    if not removed or not added:
        return {}
    meta = load_repomd(repo)
    packages = load_primary(meta)
    added_set = set(added)
    renamed = {}
    for old in removed:
        for new in sorted(added_set):
            info = packages.get(new)
            if info is None:
                continue
            if old in info["obsoletes"] or old in info["provides"]:
                renamed[old] = new
                added_set.discard(new)
                break
    return renamed


def diff(old_path, current_path, repo):
    old_file = Path(old_path)
    if not old_file.is_file():
        die("old package list not found: %s" % old_file)
    current_file = Path(current_path)
    if not current_file.is_file():
        die("current package list not found: %s" % current_file)

    _old_meta, old_names = parse_pkglist(old_file.read_text(encoding="utf-8"))
    new_meta, new_names = parse_pkglist(current_file.read_text(encoding="utf-8"))

    # 比对对象是套件身份，与平台一致：pkg-<包名>。
    old_ids = [SUITE_PREFIX + name for name in old_names]
    new_ids = [SUITE_PREFIX + name for name in new_names]
    removed = [suite for suite in old_ids if suite not in set(new_ids)]
    added = [suite for suite in new_ids if suite not in set(old_ids)]

    renamed = {}
    source_repo = repo or new_meta.get("repo", "")
    if removed and added and source_repo:
        try:
            renamed = detect_renames(
                [suite[len(SUITE_PREFIX):] for suite in removed],
                [suite[len(SUITE_PREFIX):] for suite in added],
                source_repo,
            )
        except SystemExit:
            sys.stderr.write("warning: cannot read repo metadata, rename detection skipped\n")
    renamed_ids = {SUITE_PREFIX + old: SUITE_PREFIX + new for old, new in renamed.items()}

    print("added (%d):" % (len(added) - len(renamed_ids)))
    for suite in added:
        if suite not in renamed_ids.values():
            print("  + %s" % suite)
    print("removed (%d):" % (len(removed) - len(renamed_ids)))
    for suite in removed:
        if suite not in renamed_ids:
            print("  - %s" % suite)
    print("renamed (%d):" % len(renamed_ids))
    for old, new in sorted(renamed_ids.items()):
        print("  ~ %s -> %s" % (old, new))
    return 1 if (added or removed) else 0


def main(argv=None):
    parser = argparse.ArgumentParser(
        description="generate / check / diff the per-package test suites")
    mode = parser.add_mutually_exclusive_group(required=True)
    mode.add_argument("--repo", help="repodata URL or local repodata directory")
    mode.add_argument("--check", action="store_true", help="compare repo files byte by byte")
    mode.add_argument("--diff", metavar="OLD_LIST", help="diff against an old package list")
    parser.add_argument("--out", default=".", help="packages directory (default: .)")
    parser.add_argument("--suite-dir", default=None,
                        help="suite2cases/function-test/packages directory")
    parser.add_argument("--current", default=None,
                        help="current package list for --diff (default: <out>/gen/pkglist-t2.txt)")
    args = parser.parse_args(argv)

    if args.repo:
        return generate(args.repo, args.out, args.suite_dir)
    if args.check:
        return check(args.out, args.suite_dir)
    current = args.current or str(Path(args.out) / PKGLIST_REL)
    return diff(args.diff, current, args.repo)


if __name__ == "__main__":
    sys.exit(main())
