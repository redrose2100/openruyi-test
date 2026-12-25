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
import shlex
import shutil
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

# 用例集合按「包里实际有什么」展开，不再固定三例。七类用例的触发条件全部来自
# repodata 的 filelists.xml.gz（primary.xml.gz 只有 provides/requires，没有文件清单）。
PLAN_REL = "gen/case-plan.txt"
# 单套用例数上限：超出的按顺序溢出到 pkg-<包名>-2、-3……（同一 path，不同 cases 清单）。
SUITE_MAX_CASES = 40
# 用例名规则：^[a-z0-9_]{1,60}$，从 artifact basename 派生；同一包内重名加 _2 _3。
CASE_NAME_RE = re.compile(r"^[a-z0-9_]{1,60}$")
CASE_NAME_MAX = 60
BIN_DIRS = ("/usr/bin/", "/usr/sbin/", "/usr/libexec/")
LIB_DIRS = ("/usr/lib/", "/usr/lib64/", "/lib/", "/lib64/")
CONF_PREFIX = "/etc/"
UNIT_SUFFIXES = (".service", ".socket", ".timer", ".path")
UNIT_DIRS = ("/usr/lib/systemd/system/", "/lib/systemd/system/",
             "/usr/lib64/systemd/system/", "/etc/systemd/system/")
# 每包最多测 3 个配置文件（owner/mode 与 rpm 元数据一致性逐文件比）。
CONF_MAX_CASES = 3
# 语言模块：包名或文件路径命中 python/perl 模块形态时各出 1 例。
PY_SITE_RE = re.compile(r"^/usr/lib(?:64)?/python[0-9.]+/site-packages/(.+)$")
PERL_LIB_RE = re.compile(r"^/usr/(?:share/)?perl5/(?:[a-z]+_perl/)?(.+)\.pm$")
PY_NAME_RE = re.compile(r"^python3?-([a-z0-9][a-z0-9._+-]*)$")
PERL_NAME_RE = re.compile(r"^perl-([A-Za-z0-9][A-Za-z0-9:._+-]*)$")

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

def shell_quote(text):
    """路径来自 rpm 元数据，仍然按 shell 规则引用，避免空格/引号把调用拆坏。"""
    return shlex.quote(text)


def case_slug(text):
    """artifact basename -> 用例名后缀：非法字符转 _，压缩连续 _，截断到剩余长度。"""
    slug = re.sub(r"[^a-z0-9_]", "_", (text or "").lower())
    slug = re.sub(r"_+", "_", slug).strip("_")
    return slug or "x"


def case_entry(kind, args, pkg):
    """(用例类, 参数) -> (用例描述, run_test 调用行)。"""
    if kind == "install":
        desc = "包级检查 {pkg}: dnf install 成功 / rpm -V 干净 / dnf remove 后文件消失"
        call = 'install_pkg "${PKG}"'
    elif kind == "meta":
        desc = ("包级检查 {pkg}: rpm -ql 非空 / rpm -qR 需求已满足 / "
                "rpm -qf 反查归本包 / dnf repoquery --requires 可解")
        call = 'check_meta "${PKG}"'
    elif kind == "bin":
        path = args[0]
        desc = ("包级检查 {pkg}: 可执行文件 %s 存在可执行，"
                "--version/--help/-h 至少一支返回 0" % path)
        call = 'check_bin "${PKG}" %s %s' % (shell_quote(os.path.basename(path)),
                                             shell_quote(path))
    elif kind == "unit":
        path = args[0]
        unit = os.path.basename(path)
        desc = ("包级检查 {pkg}: systemd unit %s 文件存在、systemctl cat 成功、"
                "条件满足则 start 后 active" % unit)
        call = 'check_unit "${PKG}" %s %s' % (shell_quote(unit), shell_quote(path))
    elif kind == "conf":
        path = args[0]
        desc = ("包级检查 {pkg}: 配置文件 %s 存在可读非空，"
                "mode/属主/属组与 rpm 元数据一致" % path)
        call = 'check_conf "${PKG}" %s' % shell_quote(path)
    elif kind == "lib":
        desc = ("包级检查 {pkg}: 共享库 soname %s 可被 ldconfig 解析，"
                "ldd 输出无 not found" % " ".join(args))
        call = 'check_lib "${PKG}" %s' % " ".join(shell_quote(one) for one in args)
    elif kind == "mod":
        lang, module = args
        if lang == "python":
            desc = "包级检查 {pkg}: python 模块 %s 可被 python3 导入" % module
        else:
            desc = "包级检查 {pkg}: perl 模块 %s 可被 perl 加载" % module
        call = 'check_mod "${PKG}" %s %s' % (lang, shell_quote(module))
    else:
        die("unknown case class: %s" % kind)
    return desc.format(pkg=pkg), call


def case_base_name(kind, args):
    """用例基线名（未去重、未截断）。固定类用固定名，其余从 artifact basename 派生。"""
    if kind == "install":
        return "test_pkgcheck_install"
    if kind == "meta":
        return "test_pkgcheck_meta"
    prefix = {"bin": "test_bin_", "unit": "test_unit_", "conf": "test_conf_"}
    if kind == "lib":
        return "test_lib_soname"
    if kind == "mod":
        return "test_mod_import"
    if kind in prefix:
        artifact = os.path.basename(args[0])
        if kind == "unit":
            for suffix in UNIT_SUFFIXES:
                if artifact.endswith(suffix):
                    artifact = artifact[: -len(suffix)]
                    break
        head = prefix[kind]
        return head + case_slug(artifact)[: CASE_NAME_MAX - len(head)]
    die("unknown case class: %s" % kind)


def unique_case_name(base, used):
    """同一包内重名加 _2 _3……；后缀长度算进 60 字符上限。"""
    name = base
    index = 1
    while name in used:
        index += 1
        tail = "_%d" % index
        name = base[: CASE_NAME_MAX - len(tail)] + tail
    used.add(name)
    if not CASE_NAME_RE.match(name):
        die("invalid case name generated: %s" % name)
    return name

FILELISTS_NS = "http://linux.duke.edu/metadata/filelists"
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

    # repomd.xml 位于 <repo>/repodata/repomd.xml，data 的 href 相对仓库根。
    base = repomd_url
    for _ in range(2):
        base = base.rsplit("/", 1)[0]

    # 每类 metadata 都按 repomd 里的 location 取，不拼路径。
    found = {}
    for data in root.findall("{%s}data" % REPO_NS):
        kind = data.get("type")
        if kind not in ("primary", "filelists"):
            continue
        location = data.find("{%s}location" % REPO_NS)
        checksum = data.find("{%s}checksum" % REPO_NS)
        if location is None or not location.get("href"):
            die("repomd.xml has a %s entry without location" % kind)
        found[kind] = {
            "url": base + "/" + location.get("href").lstrip("/"),
            "checksum_type": checksum.get("type") if checksum is not None else "",
            "checksum": (checksum.text or "").strip() if checksum is not None else "",
        }
    if "primary" not in found:
        die("repomd.xml has no primary metadata")
    if "filelists" not in found:
        die("repomd.xml has no filelists metadata (needed to expand per-package cases)")

    return {
        "repomd_url": repomd_url,
        "revision": revision,
        "primary_url": found["primary"]["url"],
        "primary_checksum_type": found["primary"]["checksum_type"],
        "primary_checksum": found["primary"]["checksum"],
        "filelists_url": found["filelists"]["url"],
        "filelists_checksum_type": found["filelists"]["checksum_type"],
        "filelists_checksum": found["filelists"]["checksum"],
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


def load_filelists(meta):
    """filelists.xml.gz -> {包名: [文件路径]}（只取 riscv64/noarch，源包节点跳过）。"""
    raw = fetch_bytes(meta["filelists_url"])
    if meta.get("filelists_checksum_type") == "sha256":
        digest = hashlib.sha256(raw).hexdigest()
        if digest != meta["filelists_checksum"]:
            die("filelists metadata sha256 mismatch: expected %s, got %s"
                % (meta["filelists_checksum"], digest))
    if raw[:2] == b"\x1f\x8b":
        raw = gzip.decompress(raw)
    try:
        root = ET.fromstring(raw)
    except ET.ParseError as exc:
        die("cannot parse filelists metadata: %s" % exc)

    files = {}
    for node in root.findall("{%s}package" % FILELISTS_NS):
        name = node.get("name") or ""
        arch = node.get("arch") or ""
        if not name or arch not in ("riscv64", "noarch"):
            continue
        bucket = files.setdefault(name, [])
        for one in node.findall("{%s}file" % FILELISTS_NS):
            path = (one.text or "").strip()
            # 目录条目不参与用例展开（filelists 用 type="dir" 标记），
            # 否则 /etc/foo 这种目录会被当成配置文件去比 mode/owner。
            if not path or one.get("type") == "dir" or path.endswith("/"):
                continue
            bucket.append(path)
    if not files:
        die("filelists metadata contains no riscv64/noarch package")
    return files


def soname_of(path):
    """库文件路径 -> soname。libz.so.1.3.1 的 soname 是 libz.so.1；无版本的 .so 取自身。"""
    base = os.path.basename(path)
    match = re.match(r"^(.*\.so)((?:\.[0-9]+)+)$", base)
    if match:
        return match.group(1) + "." + match.group(2).split(".")[1]
    if base.endswith(".so"):
        return base
    return ""


def _python_module(pkg, files):
    """从 site-packages 的文件路径取可导入的顶层模块名。"""
    candidates = set()
    for path in files:
        match = PY_SITE_RE.match(path)
        if not match:
            continue
        rest = match.group(1)
        head, _, tail = rest.partition("/")
        if not head or head == "__pycache__" or head.endswith((".dist-info", ".egg-info")):
            continue
        if tail:
            # 目录形态：目录下出现 __init__.py 或任意 .py/.so 才认定是模块目录
            if tail != "__init__.py" and not tail.endswith((".py", ".so")):
                continue
            name = head
        else:
            if not rest.endswith(".py"):
                continue
            name = rest[:-3]
        if re.match(r"^[A-Za-z_][A-Za-z0-9_]*$", name):
            candidates.add(name)

    if not candidates:
        return None

    norm_pkg = re.sub(r"[^a-z0-9]", "", pkg.lower())

    def rank(name):
        norm = name.lower()
        if norm == norm_pkg:
            tier = 0
        elif norm_pkg.endswith(norm) and len(norm) >= 2:
            tier = 1
        elif norm_pkg.startswith(norm) and len(norm) >= 2:
            tier = 2
        elif norm in norm_pkg:
            tier = 3
        else:
            tier = 4
        return (name.startswith("_"), tier, len(name), name)

    return sorted(candidates, key=rank)[0]


def _python_module_fallback(pkg):
    """没有任何 site-packages 明细时按包名兜底：python3-foo / python-foo -> foo。"""
    match = PY_NAME_RE.match(pkg)
    if not match:
        return None
    name = match.group(1).split(".")[0]
    if name.startswith("python-"):
        name = name[len("python-"):]
    name = name.replace("-", "_")
    if re.match(r"^[A-Za-z_][A-Za-z0-9_]*$", name):
        return name
    return None


def _perl_module(pkg, files):
    """从 /usr/share/perl5/**/*.pm 取模块名，优先与包名（perl-Foo-Bar）对上的那个。"""
    candidates = set()
    for path in files:
        match = PERL_LIB_RE.match(path)
        if not match:
            continue
        rel = match.group(1).strip("/")
        if not rel:
            continue
        candidates.add(rel.replace("/", "::"))
    if not candidates:
        return None

    expected = ""
    match = PERL_NAME_RE.match(pkg)
    if match:
        expected = match.group(1).replace("-", "::")
    if expected in candidates:
        return expected
    return sorted(candidates, key=lambda one: (one.count("::"), one))[0]


def pick_module(pkg, files):
    """(语言, 模块名)；包名或文件路径命中 python/perl 模块形态才返回。"""
    module = _python_module(pkg, files)
    if module:
        return ("python", module)
    if pkg.startswith("python"):
        module = _python_module_fallback(pkg)
        if module:
            return ("python", module)
    module = _perl_module(pkg, files)
    if module:
        return ("perl", module)
    if PERL_NAME_RE.match(pkg):
        match = PERL_NAME_RE.match(pkg)
        return ("perl", match.group(1).replace("-", "::"))
    return None


def package_plan(pkg, paths):
    """一个包的用例计划：[(class, args)]，顺序即用例顺序。"""
    files = sorted({path for path in paths if not path.endswith("/")})
    records = [("install", ()), ("meta", ())]

    for path in files:
        if path.startswith(BIN_DIRS):
            records.append(("bin", (path,)))
    for path in files:
        if path.startswith(UNIT_DIRS) and path.endswith(UNIT_SUFFIXES):
            records.append(("unit", (path,)))
    confs = [path for path in files if path.startswith(CONF_PREFIX)]
    for path in confs[:CONF_MAX_CASES]:
        records.append(("conf", (path,)))
    # 只看真正的库目录的直接子文件：site-packages 里的 C 扩展（*.cpython-*.so）
    # 与 gconv 之类子目录里的插件不是 soname，ldconfig 也不会解析它们。
    libs = [path for path in files
            if path.startswith(LIB_DIRS) and os.path.dirname(path) + "/" in LIB_DIRS]
    sonames = sorted({soname for soname in (soname_of(path) for path in libs) if soname})
    if sonames:
        records.append(("lib", tuple(sonames)))
    module = pick_module(pkg, files)
    if module:
        records.append(("mod", module))
    return records


def plan_package(pkg, paths):
    """[(class, args, 用例名)]；用例名在同一包内唯一（跨溢出套也不重名，脚本共用一个目录）。"""
    used = set()
    plan = []
    for kind, args in package_plan(pkg, paths):
        name = unique_case_name(case_base_name(kind, args), used)
        plan.append((kind, args, name))
    return plan


def split_chunks(records):
    """同一包的用例按 40 例切分：第一套保持原名，其余溢出到 -2、-3……"""
    return [records[index:index + SUITE_MAX_CASES]
            for index in range(0, len(records), SUITE_MAX_CASES)]


def plan_stats(plans):
    """用例类计数、套数、溢出套清单，供报告与 --check 输出。"""
    stats = {kind: 0 for kind in ("install", "meta", "bin", "unit", "conf", "lib", "mod")}
    suites = 0
    overflow = []
    for pkg, records in plans:
        chunks = split_chunks(records)
        suites += len(chunks)
        if len(chunks) > 1:
            overflow.append((pkg, len(chunks)))
        for kind, _args, _name in records:
            stats[kind] += 1
    stats["suites"] = suites
    stats["cases"] = sum(stats[kind] for kind in
                         ("install", "meta", "bin", "unit", "conf", "lib", "mod"))
    stats["overflow"] = overflow
    return stats


def render_plan(meta, plans):
    stats = plan_stats(plans)
    lines = [
        "# packages 用例计划（由 filelists.xml.gz 派生，勿手改；--check 会逐字节比对）",
        "# repo: %s" % meta.get("repomd_url", ""),
        "# repo-revision: %s" % meta.get("revision", ""),
        "# filelists-sha256: %s" % meta.get("filelists_checksum", ""),
        "# packages: %d" % len(plans),
        "# suites: %d（单套上限 %d 例，溢出到 pkg-<名>-2、-3……）"
        % (stats["suites"], SUITE_MAX_CASES),
        "# cases: %d" % stats["cases"],
        "# class-counts: install=%(install)d meta=%(meta)d bin=%(bin)d unit=%(unit)d "
        "conf=%(conf)d lib=%(lib)d mod=%(mod)d" % stats,
        "# overflow: %s" % (" ".join("%s=%d" % item for item in stats["overflow"]) or "-"),
        "# format: <package>\\t<class>\\t<case-name>\\t<arg>...（一行一例，顺序即用例顺序）",
    ]
    for pkg, records in plans:
        for kind, args, name in records:
            lines.append("\t".join([pkg, kind, name] + list(args)))
    return "\n".join(lines) + "\n"


REPORT_REL = "gen/coverage-report.md"
HIST_BUCKETS = (("1-2", 1, 2), ("3-5", 3, 5), ("6-10", 6, 10),
                ("11-20", 11, 20), ("21-40", 21, 40))


def coverage_report(meta, plans):
    """本次生成的实测统计：直方图、总套/总例、溢出套清单、每类条数。"""
    stats = plan_stats(plans)
    buckets = []
    for label, low, high in HIST_BUCKETS:
        count = sum(1 for _pkg, records in plans if low <= len(records) <= high)
        buckets.append((label, count))

    lines = [
        "# 包级测试覆盖报告（实测统计，不是设计文档）",
        "",
        "由 `gen/gen_pkg_cases.py` 从 `filelists.xml.gz` 生成，`--check` 逐字节比对。",
        "",
        "- repo: `%s`" % meta.get("repomd_url", ""),
        "- repo-revision: `%s`" % meta.get("revision", ""),
        "- filelists sha256: `%s`" % meta.get("filelists_checksum", ""),
        "- 包数: %d；套数: %d；用例数: %d；单套上限: %d 例"
        % (len(plans), stats["suites"], stats["cases"], SUITE_MAX_CASES),
        "",
        "## 每包例数分布",
        "",
        "| 每包例数 | 包数 | 占比 |",
        "| --- | --- | --- |",
    ]
    total = len(plans) or 1
    for label, count in buckets:
        lines.append("| %s | %d | %.1f%% |" % (label, count, 100.0 * count / total))
    overflow = stats["overflow"]
    lines.append("| >40（溢出到 -2、-3……） | %d | %.1f%% |"
                 % (len(overflow), 100.0 * len(overflow) / total))
    lines.extend([
        "",
        "最大单包例数: %d；最小单包例数: %d"
        % (max((len(records) for _pkg, records in plans), default=0),
           min((len(records) for _pkg, records in plans), default=0)),
        "",
        "## 每类用例条数",
        "",
        "| 类 | 条数 |",
        "| --- | --- |",
        "| install（安装/卸载） | %d |" % stats["install"],
        "| meta（元数据自洽） | %d |" % stats["meta"],
        "| bin（可执行） | %d |" % stats["bin"],
        "| unit（systemd unit） | %d |" % stats["unit"],
        "| conf（配置文件） | %d |" % stats["conf"],
        "| lib（共享库） | %d |" % stats["lib"],
        "| mod（语言模块） | %d |" % stats["mod"],
        "| 合计 | %d |" % stats["cases"],
        "",
        "## 溢出套清单（包名 → 套数）",
        "",
    ])
    if overflow:
        lines.append("| 包名 | 例数 | 套数 |")
        lines.append("| --- | --- | --- |")
        cases = dict(plans)
        for pkg, count in overflow:
            lines.append("| %s | %d | %d |" % (pkg, len(cases[pkg]), count))
    else:
        lines.append("无（所有包都在单套 40 例以内）")
    lines.append("")
    return "\n".join(lines)


def parse_plan(text):
    """case-plan.txt -> (元数据 dict, [(包名, [(class, args, 用例名)])])，保持文件顺序。"""
    meta = {}
    plans = []
    current = None
    for line in text.splitlines():
        if not line.strip():
            continue
        if line.startswith("#"):
            body = line[1:].strip()
            if ":" in body:
                key, value = body.split(":", 1)
                meta[key.strip()] = value.strip()
            continue
        fields = line.split("\t")
        if len(fields) < 3:
            die("case plan line has fewer than 3 fields: %r" % line)
        pkg, kind, name = fields[0], fields[1], fields[2]
        args = tuple(fields[3:])
        if current is None or current[0] != pkg:
            current = (pkg, [])
            plans.append(current)
        current[1].append((kind, args, name))
    if not plans:
        die("case plan has no case entry")
    return meta, plans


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


def suite_json(pkg, names, heavy=False):
    data = {
        "path": "$OET_PATH/%s/%s" % (CASE_DIR_REL, pkg),
        "machine type": "kvm",
        "machine num": 1,
    }
    if heavy:
        data["heavy"] = 1
    data["cases"] = [{"name": name} for name in names]
    return json.dumps(data, indent=4) + "\n"


def case_script(pkg, kind, args):
    desc, call = case_entry(kind, args, pkg)
    return CASE_TMPL.format(
        license=LICENSE_HEADER,
        desc=desc,
        pkg=pkg,
        call=call,
    )


def suite_file(pkg, index=1):
    if index <= 1:
        return SUITE_PREFIX + pkg + ".json"
    return "%s%s-%d.json" % (SUITE_PREFIX, pkg, index)


def expected_artifacts(pkg, records, heavy=False):
    """一个包的全部生成物：{脚本文件名: 文本}、{套件 json 名: 文本}。"""
    scripts = {}
    for kind, args, name in records:
        scripts[name + ".sh"] = case_script(pkg, kind, args)
    suites = {}
    for index, chunk in enumerate(split_chunks(records), 1):
        suites[suite_file(pkg, index)] = suite_json(
            pkg, [name for _kind, _args, name in chunk], heavy)
    return scripts, suites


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


def plan_for(meta, names, filelists):
    """[(包名, [(class, args, 用例名)])]：清单顺序 + 每包按 filelists 展开。"""
    return [(pkg, plan_package(pkg, filelists.get(pkg, []))) for pkg in names]


def write_generated(out_dir, suite_dir, meta, names, heavy=(), filelists=None):
    pkglist_path = out_dir / PKGLIST_REL
    write_text(pkglist_path, render_pkglist(meta, names, heavy))
    heavy = set(heavy)

    case_dir = out_dir
    suite_path = suite_dir
    suite_path.mkdir(parents=True, exist_ok=True)

    plans = plan_for(meta, names, filelists or {})
    write_text(out_dir / PLAN_REL, render_plan(meta, plans))
    write_text(out_dir / REPORT_REL, coverage_report(meta, plans))

    wanted = set(names)
    for pkg, records in plans:
        scripts, suites = expected_artifacts(pkg, records, pkg in heavy)
        pkg_dir = case_dir / pkg
        # 用例名按覆盖派生，和上一批的固定三件套不同名：先清空目录再写，避免残留。
        if pkg_dir.is_dir():
            for stale in pkg_dir.iterdir():
                if stale.is_file() or stale.is_symlink():
                    stale.unlink()
        for file_name, text in scripts.items():
            write_text(pkg_dir / file_name, text)
        for file_name, text in suites.items():
            write_text(suite_path / file_name, text)

    expected_suites = set()
    for pkg, records in plans:
        for index in range(1, len(split_chunks(records)) + 1):
            expected_suites.add(suite_file(pkg, index))

    # 与清单同步：清掉上一批遗留的包目录与套件 json（gen/lib 不是包名）。
    keep = {"gen", "lib"}
    for entry in sorted(case_dir.iterdir()):
        if not entry.is_dir() or entry.name in keep or entry.name in wanted:
            continue
        for stale in entry.iterdir():
            if stale.is_dir():
                shutil.rmtree(stale)
            else:
                stale.unlink()
        entry.rmdir()
    for entry in sorted(suite_path.glob("*.json")):
        if entry.stem.startswith(SUITE_PREFIX) and entry.name not in expected_suites:
            entry.unlink()


def generate(repo, out, suite_dir):
    meta = load_repomd(repo)
    packages = load_primary(meta)
    names = rank_packages(packages)
    heavy = heavy_packages(names, packages)
    filelists = load_filelists(meta)
    out_dir, suite_path = resolve_paths(out, suite_dir)
    write_generated(out_dir, suite_path, meta, names, heavy, filelists)
    stats = plan_stats(plan_for(meta, names, filelists))
    print("generated %d package(s), %d suite(s), %d case(s) "
          "(install=%d meta=%d bin=%d unit=%d conf=%d lib=%d mod=%d); "
          "repo revision %s"
          % (len(names), stats["suites"], stats["cases"], stats["install"],
             stats["meta"], stats["bin"], stats["unit"], stats["conf"],
             stats["lib"], stats["mod"], meta.get("revision", "")))
    if stats["overflow"]:
        print("overflow suites: %s"
              % " ".join("%s=%d" % item for item in stats["overflow"]))
    return 0


def compare_file(path, expected_text, errors):
    if not path.is_file():
        errors.append("missing: %s" % path)
        return
    actual = normalize_newlines(path.read_bytes())
    expected = expected_text.encode("utf-8")
    if actual != expected:
        errors.append("differs: %s" % path)


def read_text(path):
    return normalize_newlines(path.read_bytes()).decode("utf-8")


def check_plan(out_dir, names, heavy, repo, errors):
    """用例计划：emitted == inventory，且清单/计划/套件三层一一对齐。"""
    plan_path = out_dir / PLAN_REL
    if not plan_path.is_file():
        errors.append("missing: %s（用例计划是 --check 的 inventory 来源）" % plan_path)
        return None
    plan_meta, plans = parse_plan(read_text(plan_path))

    plan_names = [pkg for pkg, _records in plans]
    if plan_names != list(names):
        errors.append("case plan package order differs from %s" % PKGLIST_REL)

    report_path = out_dir / REPORT_REL
    if not report_path.is_file():
        errors.append("missing: %s" % report_path)
    else:
        report_meta = {
            "repomd_url": plan_meta.get("repo", ""),
            "revision": plan_meta.get("repo-revision", ""),
            "filelists_checksum": plan_meta.get("filelists-sha256", ""),
        }
        if read_text(report_path) != coverage_report(report_meta, plans):
            errors.append("differs: %s" % report_path)

    rendered = render_plan(
        {
            "repomd_url": plan_meta.get("repo", ""),
            "revision": plan_meta.get("repo-revision", ""),
            "filelists_checksum": plan_meta.get("filelists-sha256", ""),
        },
        plans,
    )
    if read_text(plan_path) != rendered:
        errors.append("differs: %s（头部或顺序不是规范形态）" % plan_path)

    if repo:
        live_meta = load_repomd(repo)
        live_files = load_filelists(live_meta)
        live_plans = plan_for(live_meta, names, live_files)
        if render_plan(live_meta, live_plans) != rendered:
            errors.append(
                "case plan differs from the live filelists of %s（filelists-sha256 %s）"
                % (live_meta.get("repomd_url", repo), live_meta.get("filelists_checksum", "")))
    return plans


def check(out, suite_dir, repo=None):
    out_dir, suite_path = resolve_paths(out, suite_dir)
    pkglist_path = out_dir / PKGLIST_REL
    if not pkglist_path.is_file():
        die("package list not found: %s" % pkglist_path)

    raw = read_text(pkglist_path)
    meta, names = parse_pkglist(raw)
    heavy = set(meta.get("heavy", "").split())
    errors = []

    rendered = render_pkglist(
        {"repomd_url": meta.get("repo", ""), "revision": meta.get("repo-revision", "")},
        names,
        heavy,
    )
    if raw != rendered:
        errors.append("differs: %s (header or ordering is not canonical)" % pkglist_path)

    plans = check_plan(out_dir, names, heavy, repo, errors)
    if plans is None:
        for one in errors:
            sys.stderr.write("error: %s\n" % one)
        print("check failed: %d difference(s)" % len(errors))
        return 1

    wanted = set(names)
    keep = {"gen", "lib"}
    stats = plan_stats(plans)
    emitted_cases = 0
    emitted_suites = 0
    expected_suite_names = set()
    # 不变量自检用的实测值，最后一起打印，便于交付时贴输出。
    stats_max_cases = 0
    stats_min_cases = None
    stats_duplicate = 0
    stats_empty = 0

    for pkg, records in plans:
        # 用例名必须能从 (class, args) 复现：同一套生成器、同一份 inventory。
        used = set()
        for kind, args, name in records:
            derived = unique_case_name(case_base_name(kind, args), used)
            if derived != name:
                errors.append("case name drift: %s/%s 期望 %s 实测 %s"
                              % (pkg, kind, derived, name))
        if len(records) < 2:
            errors.append("suite %s%s has %d case(s) (< 2)"
                          % (SUITE_PREFIX, pkg, len(records)))
        chunks = split_chunks(records)
        package_names = set()
        for index, chunk in enumerate(chunks, 1):
            if not chunk:
                errors.append("suite %s%s has empty cases" % (SUITE_PREFIX, pkg))
            if len(chunk) > SUITE_MAX_CASES:
                errors.append("suite %s%d has %d case(s) (> %d)"
                              % (suite_file(pkg, index), len(chunk), SUITE_MAX_CASES))
            if len({name.lower() for _kind, _args, name in chunk}) != len(chunk):
                errors.append("duplicate case name inside %s" % suite_file(pkg, index))
            # 溢出套共用同一个用例目录，重名范围是整个包，不是单套。
            for _kind, _args, name in chunk:
                if name.lower() in package_names:
                    errors.append("duplicate case name across suites of %s: %s" % (pkg, name))
                package_names.add(name.lower())
            expected_suite_names.add(suite_file(pkg, index))
            emitted_suites += 1
            if len(chunk) > stats_max_cases:
                stats_max_cases = len(chunk)
        if stats_min_cases is None or len(records) < stats_min_cases:
            stats_min_cases = len(records)
        stats_duplicate += len(records) - len(package_names)
        stats_empty += sum(1 for chunk in chunks if not chunk)
        emitted_cases += len(records)

        scripts, suites = expected_artifacts(pkg, records, pkg in heavy)
        pkg_dir = out_dir / pkg
        if pkg_dir.is_dir():
            actual = {entry.name for entry in pkg_dir.iterdir() if entry.is_file()}
            for file_name in sorted(set(scripts) - actual):
                errors.append("missing: %s" % (pkg_dir / file_name))
            for file_name in sorted(actual - set(scripts)):
                errors.append("orphan case script: %s" % (pkg_dir / file_name))
        for file_name, text in scripts.items():
            compare_file(pkg_dir / file_name, text, errors)
        for file_name, text in suites.items():
            compare_file(suite_path / file_name, text, errors)

    # 不变量：emitted == inventory（计划），且每类条数与计划一致。
    plan_cases = sum(len(records) for _pkg, records in plans)
    plan_suites = sum(len(split_chunks(records)) for _pkg, records in plans)
    if emitted_cases != plan_cases:
        errors.append("emitted_cases(%d) != inventory_cases(%d)" % (emitted_cases, plan_cases))
    if emitted_suites != plan_suites:
        errors.append("emitted_suites(%d) != inventory_suites(%d)" % (emitted_suites, plan_suites))

    if out_dir.is_dir():
        for entry in sorted(out_dir.iterdir()):
            if entry.is_dir() and entry.name not in keep and entry.name not in wanted:
                errors.append("orphan: %s" % entry)
    if suite_path.is_dir():
        for entry in sorted(suite_path.glob("*.json")):
            if not entry.name:
                continue
            if not entry.stem.startswith(SUITE_PREFIX):
                errors.append("stray suite (no %s prefix): %s" % (SUITE_PREFIX, entry))
                continue
            if entry.name not in expected_suite_names:
                errors.append("orphan: %s" % entry)

    if errors:
        for one in errors:
            sys.stderr.write("error: %s\n" % one)
        print("check failed: %d difference(s)" % len(errors))
        return 1
    print("check ok: %d package(s), %d suite(s), %d case(s); "
          "class-counts: install=%d meta=%d bin=%d unit=%d conf=%d lib=%d mod=%d; "
          "invariants: emitted_cases=%d == inventory_cases=%d, "
          "max_cases_per_suite=%d (<= %d), min_cases_per_package=%d (>= 2), "
          "duplicate_names=%d, empty_suites=%d"
          % (len(names), stats["suites"], stats["cases"], stats["install"],
             stats["meta"], stats["bin"], stats["unit"], stats["conf"],
             stats["lib"], stats["mod"], emitted_cases, plan_cases,
             stats_max_cases, SUITE_MAX_CASES, stats_min_cases or 0,
             stats_duplicate, stats_empty))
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
    # --repo 单独用是生成；与 --check 同用表示「再按线上 filelists 复算 inventory 并比对」；
    # 与 --diff 同用是改名检测的数据源。
    parser.add_argument("--repo", help="repodata URL or local repodata directory")
    parser.add_argument("--check", action="store_true",
                        help="compare repo files byte by byte (可叠加 --repo 复算 inventory)")
    parser.add_argument("--diff", metavar="OLD_LIST", help="diff against an old package list")
    parser.add_argument("--out", default=".", help="packages directory (default: .)")
    parser.add_argument("--suite-dir", default=None,
                        help="suite2cases/function-test/packages directory")
    parser.add_argument("--current", default=None,
                        help="current package list for --diff (default: <out>/gen/pkglist-t2.txt)")
    args = parser.parse_args(argv)
    if not (args.check or args.repo or args.diff):
        parser.error("one of --repo / --check / --diff is required")

    if args.check:
        return check(args.out, args.suite_dir, args.repo)
    if args.repo:
        return generate(args.repo, args.out, args.suite_dir)
    current = args.current or str(Path(args.out) / PKGLIST_REL)
    return diff(args.diff, current, args.repo)


if __name__ == "__main__":
    sys.exit(main())
