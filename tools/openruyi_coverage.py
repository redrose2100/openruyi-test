#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""重算 openRuyi 测试覆盖台账（issue #7）里的两张仓内可算的表。

用法：
  python3 tools/openruyi_coverage.py                       # 用 gitlab/openruyi
  python3 tools/openruyi_coverage.py --ref origin/openruyi
  python3 tools/openruyi_coverage.py --json                 # 只输出机器可读结果

为什么要有这个脚本：
  issue #7 是 `openruyi` 分支的覆盖台账，分支头一变三张表就得重算。
  手写数字必然过期（2026-12-25 之前就是手写的，套表虽然还对，但
  「未实现」那一栏的判据没跟上上游的 `可自动化` 字段）。
  所以套数/例数/机器数一律从 suite2cases 现算，不许手抄。

输出的第一张表直接贴进 issue；第三张（未实现清单及上游 `可自动化` 判定）
需要访问上游仓，用 --upstream 另跑（见 tools/openruyi_upstream_gap.py）。
"""

import argparse
import json
import subprocess
import sys

BRANCH = "gitlab/openruyi"


def git(*args):
    return subprocess.check_output(["git"] + list(args), text=True)


def load_suites(ref):
    out = []
    files = git("ls-tree", "-r", "--name-only", ref, "--", "suite2cases").split()
    for path in files:
        if not path.endswith(".json"):
            continue
        try:
            data = json.loads(git("show", "%s:%s" % (ref, path)))
        except Exception:
            continue
        cases = data.get("cases") or []
        if not cases:
            continue
        out.append(
            {
                "suite": path.rsplit("/", 1)[-1][:-5],
                "path": path,
                "cases": len(cases),
                "machine_num": data.get("machine num", 1),
            }
        )
    out.sort(key=lambda item: item["suite"])
    return out


def render_table(suites):
    lines = ["| # | 测试套（suite） | 用例数 | 机器数 |", "|---|---|---|---|"]
    for idx, item in enumerate(suites, 1):
        lines.append(
            "| %d | `%s` | %d | %s |"
            % (idx, item["suite"], item["cases"], item["machine_num"])
        )
    lines.append(
        "| | **合计** | **%d** | |"
        % sum(item["cases"] for item in suites)
    )
    return "\n".join(lines)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--ref", default=BRANCH)
    parser.add_argument("--json", action="store_true")
    args = parser.parse_args()

    head = git("rev-parse", "--short", args.ref).strip()
    suites = load_suites(args.ref)

    if args.json:
        print(json.dumps({"ref": args.ref, "head": head, "suites": suites}, ensure_ascii=False, indent=2))
        return 0

    print("取数：%s = %s" % (args.ref, head))
    print("套数 %d ／ 例数 %d" % (len(suites), sum(item["cases"] for item in suites)))
    print()
    print(render_table(suites))
    return 0


if __name__ == "__main__":
    sys.exit(main())
