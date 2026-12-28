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

 @Desc : 从 repodata 的 filelists 离线派生「包完整性扇扫」候选，并按时间预算切成多包一例。

候选不靠猜：filelists.xml.gz 里带 /usr/bin/ 或 /usr/sbin/ 下文件的包才算候选；
已经在 packages/gen/pkglist-t2.txt（每包一套那一层）里的包不再安排——扇扫是
「广度优先、低单包成本」的第二张网，两层互补而不是重复。

排序（同一档内按包名 LC_ALL=C）：
  A 档：带 /usr/lib/systemd/system/*.service —— 覆盖「有 unit 但服务起不来」；
  B 档：包名首段（按 '-' 切）在仓库里还有同族包 —— 覆盖「子包在主包里没声明依赖」；
  C 档：其余。

打包：单包权重 = 12 + size/8MiB + 0.2*bin数 + 25*unit数 + 2（秒），
一例累计到 420s 或 12 个包就换例；单包权重超预算时独占一例。
用例数 20 例/套，本批 3 套（= 60 例），剩余候选留给后续批次。

用法：
  python3 gen_sweep_cases.py --repo <本地 repodata 目录|repomd.xml|URL>
  python3 gen_sweep_cases.py --check
  python3 gen_sweep_cases.py --dry-run
"""

import argparse
import importlib.util
import json
import os
import shlex
import sys
from pathlib import Path

HERE = Path(__file__).resolve()
SWEEP_DIR = HERE.parents[1]
REPO_ROOT = HERE.parents[4]
GEN_DIR = SWEEP_DIR / "gen"
PKG_GEN = REPO_ROOT / "testcases/function-test/packages/gen/gen_pkg_cases.py"
SUITE_GATE = REPO_ROOT / ".github/scripts/check_suite_cases.py"
PKGLIST = REPO_ROOT / "testcases/function-test/packages/gen/pkglist-t2.txt"
SUITE_DIR = REPO_ROOT / "suite2cases/function-test/packages-sweep"
PLAN_REL = "gen/sweep-plan.txt"

BIN_DIRS = ("/usr/bin/", "/usr/sbin/")
# 只收 /usr/lib/systemd/system（openEuler 上 /lib/systemd/system 是它的兼容路径）。
# /etc/systemd/system 里的同名文件是管理员覆盖，不是包声明的 unit。
UNIT_DIRS = ("/usr/lib/systemd/system/", "/lib/systemd/system/")

CASE_TMPL_HEAD = """\
#!/usr/bin/bash

{license}
# #############################################
# @Author    :   openruyi-autotest
# @Contact   :   openruyi@osssc.ac.cn
# @License   :   Mulan PSL v2
# @Desc      :   包完整性扇扫 {suite} 第 {index} 例：覆盖 {npkg} 个包（{plist}），
#                逐包 dnf install -> /usr/bin、/usr/sbin 声明文件 --version/--help -> unit 启动 -> post_test 卸载
# 覆盖包数    : {npkg}（bin {nbin} 项，unit {nunit} 项）；时间预算 300~480s，本例预估 {est}s
# #############################################

source "${{OET_PATH}}/libs/locallibs/common_lib.sh"
source "${{OET_PATH}}/testcases/function-test/packages-sweep/lib/pkgsweep.sh"

EXECUTE_T=600
# 本例是否含 systemd unit 检查：为 1 时 pkgsweep_init 先证 systemd 总线可用，
# 不可用就整例 exit 255（skip），避免把「容器里没有 systemd」记成「服务起不来」。
SWEEP_HAS_UNITS={has_units}

function pre_test() {{
    LOG_INFO "Start to prepare the test environment."
    pkgsweep_init
    LOG_INFO "End to prepare the test environment."
}}

function run_test() {{
    LOG_INFO "Start to run test."
{body}
    LOG_INFO "End to run test."
    return 0
}}

function post_test() {{
    LOG_INFO "Start to restore the test environment."
    pkgsweep_cleanup
    LOG_INFO "End to restore the test environment."
}}

main "$@"
"""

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

# 单例时间预算：下限 300s、上限 480s（EXECUTE_T=600 留 120s 给 post_test 卸载与抖动）。
# 估算没跑过真机，所以两头都留余量：小包一例 ~20 个，unit 多的包一例 ~8 个。
CASE_FLOOR_SEC = 300
CASE_BUDGET_SEC = 480
CASE_MAX_PKGS = 20
CASES_PER_SUITE = 20
DEFAULT_SUITES = 3
INSTALL_BASE_SEC = 14.0
RPM_BYTES_PER_SEC = 8 * 1024 * 1024
BIN_PROBE_SEC = 0.2
UNIT_SEC = 25.0
PKG_OVERHEAD_SEC = 2.0


def die(message):
    sys.stderr.write("error: %s\n" % message)
    sys.exit(2)


def load_suite_gate():
    """直接复用套件门禁里的物理机信号正则，避免生成器与门禁各写一份、日后再分叉。"""
    spec = importlib.util.spec_from_file_location("check_suite_cases", SUITE_GATE)
    if spec is None or spec.loader is None:
        die("cannot load %s" % SUITE_GATE)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def load_pkg_gen():
    """复用「每包一套」层的 repodata 解析（校验 sha256、过滤 riscv64/noarch、跳过源包）。"""
    spec = importlib.util.spec_from_file_location("gen_pkg_cases", PKG_GEN)
    if spec is None or spec.loader is None:
        die("cannot load %s" % PKG_GEN)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def read_pkglist():
    """每包一套那一层已覆盖的包名。文件缺失时不做排除，但要打出来。"""
    if not PKGLIST.is_file():
        sys.stderr.write("warn: %s not found, no coverage exclusion applied\n" % PKGLIST)
        return set()
    listed = set()
    with PKGLIST.open("r", encoding="utf-8") as handle:
        for line in handle:
            name = line.strip()
            if name and not name.startswith("#"):
                listed.add(name)
    return listed


def package_bins(files):
    return sorted(one for one in files if one.startswith(BIN_DIRS))


def package_units(files):
    return sorted(one for one in files
                  if one.startswith(UNIT_DIRS) and one.endswith(".service"))


def estimate_seconds(bins, units, size_bytes):
    return (INSTALL_BASE_SEC
            + float(size_bytes) / RPM_BYTES_PER_SEC
            + BIN_PROBE_SEC * len(bins)
            + UNIT_SEC * len(units)
            + PKG_OVERHEAD_SEC)


def is_subpackage_family(name, names):
    """名形如「主包-子包」或「主包」且有同名子包：两种形态都算同族包。

    只用首段（按 '-' 切第一段）判断会把大半个仓库都算成同族——`re2c`、
    `socat` 这类单包名没有同族问题。所以要求前缀/后缀是仓库里真实存在的包名，
    这正是「子包存在但主包没声明依赖」的发生形态。
    """
    parts = name.split("-")
    for pos in range(1, len(parts)):
        if "-".join(parts[:pos]) in names:
            return True
    prefix = name + "-"
    for other in names:
        if other.startswith(prefix):
            return True
    return False


def build_candidates(filelists, packages, covered):
    """候选 = 声明了 /usr/bin 或 /usr/sbin 文件、且不在每包一套清单里的非数据包。"""
    gen = load_pkg_gen()
    gate = load_suite_gate()
    all_names = set(filelists)

    buckets = {"A": [], "B": [], "C": []}
    excluded_pattern = 0
    excluded_physical = 0
    covered_count = 0
    for name in sorted(filelists):
        files = filelists[name]
        bins = package_bins(files)
        if not bins:
            continue
        # 与每包一套层同一套「装上也没有可测行为」的排除口径，避免两层的排除规则分叉。
        if gen.EXCLUDE_RE.search(name) or gen.EXT_EXCLUDE_RE.search(name):
            excluded_pattern += 1
            continue
        if name in covered:
            covered_count += 1
            continue
        # 扇扫只跑 --version/--help，不需要真硬件；但 case 脚本正文里出现 ipmitool、
        # /dev/ipmi*、sriov_numvfs 会被 check_suite_cases 判成「物理机独占」，整例
        # 就必须声明 machine type=physical。为了不占物理机，这类包整包不排。
        if gate.PHYSICAL_ONLY_RE.search(name) or any(
                gate.PHYSICAL_ONLY_RE.search(one) for one in bins):
            excluded_physical += 1
            continue
        if package_units(files):
            buckets["A"].append(name)
        elif is_subpackage_family(name, all_names):
            buckets["B"].append(name)
        else:
            buckets["C"].append(name)
    meta = {
        "excluded_pattern": excluded_pattern,
        "excluded_physical": excluded_physical,
        "covered_by_pkglist": covered_count,
    }
    ordered = []
    for tag in ("A", "B", "C"):
        for name in buckets[tag]:
            ordered.append((tag, name))
    return ordered, meta


def pack_cases(ordered, filelists, packages):
    """按权重把排好序的候选切成一例 N 包：到下限（300s）就换例，到上限（480s）或
    20 个包必须换例；单包权重超上限时独占一例。"""
    cases = []
    current = []
    current_sec = 0.0
    for tag, name in ordered:
        bins = package_bins(filelists[name])
        units = package_units(filelists[name])
        size = packages.get(name, {}).get("size", 0)
        weight = estimate_seconds(bins, units, size)
        if current and (len(current) >= CASE_MAX_PKGS or current_sec + weight > CASE_BUDGET_SEC):
            cases.append(current)
            current = []
            current_sec = 0.0
        current.append({
            "name": name,
            "class": tag,
            "bins": bins,
            "units": units,
            "weight": weight,
        })
        current_sec += weight
        if current_sec >= CASE_FLOOR_SEC:
            cases.append(current)
            current = []
            current_sec = 0.0
    if current:
        cases.append(current)
    return cases

def suite_name(index):
    return "sweep-%03d" % index


def case_name(suite_index, case_index):
    return "test_sweep_s%03d_c%02d" % (suite_index, case_index)


def render_case(suite_index, case_index, case_pkgs):
    lines = []
    for pkg in case_pkgs:
        args = [shlex.quote(pkg["name"])]
        args.extend(shlex.quote("bin:" + one) for one in pkg["bins"])
        args.extend(shlex.quote("unit:" + one) for one in pkg["units"])
        lines.append("    pkgsweep_package %s \\" % args[0])
        for pos, one in enumerate(args[1:]):
            tail = " \\" if pos < len(args) - 2 else ""
            lines.append("        %s%s" % (one, tail))
    names = " ".join(pkg["name"] for pkg in case_pkgs)
    nbin = sum(len(pkg["bins"]) for pkg in case_pkgs)
    nunit = sum(len(pkg["units"]) for pkg in case_pkgs)
    est = int(round(sum(pkg["weight"] for pkg in case_pkgs)))
    return CASE_TMPL_HEAD.format(
        license=LICENSE_HEADER,
        suite=suite_name(suite_index),
        index=case_index,
        npkg=len(case_pkgs),
        plist=names,
        nbin=nbin,
        nunit=nunit,
        est=est,
        has_units="1" if nunit else "0",
        body="\n".join(lines),
    )


def render_suite_json(suite_index, case_names):
    data = {
        "path": "$OET_PATH/testcases/function-test/packages-sweep/%s" % suite_name(suite_index),
        "machine type": "kvm",
        "machine num": 1,
        "cases": [{"name": one} for one in case_names],
    }
    return json.dumps(data, ensure_ascii=False, indent=4) + "\n"


def render_plan(meta, suites, planned_pkgs, remaining):
    lines = [
        "# packages-sweep 用例计划（由 filelists.xml.gz 派生，勿手改；--check 会逐字节比对）",
        # 不写 repomd 的具体路径：本机是 file:// 缓存、CI 上是 https，
        # 同一份 repodata 会因路径不同而让 --check 报 outdated（内容其实一致）。
        # revision + filelists 校验和才是这份清单的身份。
        "# repo-revision: %s" % meta["revision"],
        "# filelists-sha256: %s" % meta["filelists_checksum"],
        "# candidates: %d（带 /usr/bin 或 /usr/sbin 文件、且不在每包一套清单里）"
        % meta["candidates"],
        "# dropped-by-pattern: %d（debuginfo/-devel/-doc/字体等无可测行为的包）"
        % meta["excluded_pattern"],
        "# dropped-by-pkglist: %d（已由 packages/ 每包一套覆盖，扇扫不重复安排）"
        % meta["covered_by_pkglist"],
        "# dropped-by-physical: %d（ipmitool / /dev/ipmi* / sriov 这类会触发"
        "「machine type=physical」门禁的包）" % meta["excluded_physical"],
        "# suites: %d（%d 例/套），cases: %d" % (len(suites), CASES_PER_SUITE, meta["cases"]),
        "# packages-planned: %d，remaining-for-next-batch: %d" % (planned_pkgs, remaining),
        "# budget: 单包 = %g + size/%dMiB + %g*bin + %g*unit + %g 秒；"
        "单例到 %ds 换例，<= %ds 且 <= %d 包（EXECUTE_T=600 是硬上限）"
        % (INSTALL_BASE_SEC, RPM_BYTES_PER_SEC // (1024 * 1024), BIN_PROBE_SEC,
           UNIT_SEC, PKG_OVERHEAD_SEC, CASE_FLOOR_SEC, CASE_BUDGET_SEC, CASE_MAX_PKGS),
        "# format: <suite>\\t<case>\\t<class-counts A/B/C>\\t<pkgs>\\t<est-sec>\\t<package>...",
    ]
    for suite_index, suite_cases in suites:
        for case_index, case_pkgs in suite_cases:
            letters = {"A": 0, "B": 0, "C": 0}
            for pkg in case_pkgs:
                letters[pkg["class"]] += 1
            est = int(round(sum(pkg["weight"] for pkg in case_pkgs)))
            lines.append("\t".join([
                suite_name(suite_index),
                case_name(suite_index, case_index),
                "A=%d B=%d C=%d" % (letters["A"], letters["B"], letters["C"]),
                str(len(case_pkgs)),
                str(est),
                " ".join(pkg["name"] for pkg in case_pkgs),
            ]))
    return "\n".join(lines) + "\n"


def build_outputs(args):
    pkg_gen = load_pkg_gen()
    meta = pkg_gen.load_repomd(args.repo)
    packages = pkg_gen.load_primary(meta)
    filelists = pkg_gen.load_filelists(meta)
    covered = read_pkglist()

    ordered, drop_meta = build_candidates(filelists, packages, covered)
    all_cases = pack_cases(ordered, filelists, packages)

    suites = []
    files = {}
    planned = 0
    for suite_index in range(1, args.suites + 1):
        chunk = all_cases[(suite_index - 1) * args.cases_per_suite:suite_index * args.cases_per_suite]
        if not chunk:
            break
        case_entries = []
        names = []
        for offset, case_pkgs in enumerate(chunk, 1):
            name = case_name(suite_index, offset)
            names.append(name)
            case_entries.append((offset, case_pkgs))
            planned += len(case_pkgs)
            files["testcases/function-test/packages-sweep/%s/%s.sh"
                  % (suite_name(suite_index), name)] = render_case(suite_index, offset, case_pkgs)
        suites.append((suite_index, case_entries))
        files["suite2cases/function-test/packages-sweep/%s.json" % suite_name(suite_index)] = \
            render_suite_json(suite_index, names)

    meta.update({
        "candidates": len(ordered),
        "excluded_pattern": drop_meta["excluded_pattern"],
        "excluded_physical": drop_meta["excluded_physical"],
        "covered_by_pkglist": drop_meta["covered_by_pkglist"],
        # cases 是例数（不是包数）。
        "cases": sum(len(case_list) for _, case_list in suites),
    })
    files["testcases/function-test/packages-sweep/" + PLAN_REL] = render_plan(
        meta, suites, planned, len(ordered) - planned)
    return files, suites


def expected_stale(files):
    """生成器自己的产物之外，同名前缀的残留（套数/例数缩小时）必须被删掉。"""
    stale = []
    sweep_root = SWEEP_DIR
    if sweep_root.is_dir():
        for child in sorted(sweep_root.iterdir()):
            if not child.is_dir() or not child.name.startswith("sweep-"):
                continue
            for script in sorted(child.glob("test_sweep_*.sh")):
                rel = script.relative_to(REPO_ROOT).as_posix()
                if rel not in files:
                    stale.append(rel)
    if SUITE_DIR.is_dir():
        for child in sorted(SUITE_DIR.glob("sweep-*.json")):
            rel = child.relative_to(REPO_ROOT).as_posix()
            if rel not in files:
                stale.append(rel)
    return stale


def write_outputs(files):
    for rel, text in files.items():
        target = REPO_ROOT / rel
        target.parent.mkdir(parents=True, exist_ok=True)
        with target.open("w", encoding="utf-8", newline="\n") as handle:
            handle.write(text)
    for rel in expected_stale(files):
        (REPO_ROOT / rel).unlink()
        print("removed stale %s" % rel)


def check_outputs(files):
    problems = []
    for rel in sorted(files):
        target = REPO_ROOT / rel
        if not target.is_file():
            problems.append("missing: %s" % rel)
            continue
        with target.open("r", encoding="utf-8", newline="") as handle:
            current = handle.read()
        if current != files[rel]:
            problems.append("outdated: %s" % rel)
    for rel in expected_stale(files):
        problems.append("stale: %s" % rel)
    if problems:
        for one in problems:
            print(one)
        print("%d generated file(s) differ; rerun gen_sweep_cases.py" % len(problems))
        return 1
    print("gen_sweep_cases: %d generated file(s) up to date" % len(files))
    return 0


def main():
    parser = argparse.ArgumentParser(description="生成包完整性扇扫用例")
    parser.add_argument("--repo", default=os.environ.get("SWEEP_REPO", ""),
                        help="repodata 来源：repomd.xml 的本地路径 / 本地 repodata 目录 / URL"
                             "（也可用环境变量 SWEEP_REPO）")
    parser.add_argument("--suites", type=int, default=DEFAULT_SUITES)
    parser.add_argument("--cases-per-suite", type=int, default=CASES_PER_SUITE)
    parser.add_argument("--check", action="store_true", help="只校验产物是否最新")
    parser.add_argument("--dry-run", action="store_true", help="只打印计划，不写文件")
    args = parser.parse_args()
    if not args.repo:
        die("--repo is required (or set SWEEP_REPO): 离线生成需要 repodata 的 filelists")

    files, suites = build_outputs(args)
    if args.check:
        return check_outputs(files)

    plan_text = files["testcases/function-test/packages-sweep/" + PLAN_REL]
    if args.dry_run:
        sys.stdout.write(plan_text)
        return 0

    write_outputs(files)
    print("wrote %d files: %d suites, %d cases"
          % (len(files), len(suites), sum(len(case_list) for _, case_list in suites)))
    return 0


if __name__ == "__main__":
    sys.exit(main())
