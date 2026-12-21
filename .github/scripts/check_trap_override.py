#!/usr/bin/python3
# -*- coding: utf-8 -*-
"""
 Copyright (c) [2026] Huawei Technologies Co.,Ltd.ALL rights reserved.
 This program is licensed under Mulan PSL v2.
 You can use it according to the terms and conditions of the Mulan PSL v2.
          http://license.coscl.org.cn/MulanPSL2
 THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
 EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
 MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
 See the Mulan PSL v2 for more details.

 @Desc : 禁止用例再写 `trap … EXIT`。

common_lib.sh 在 main() 里安装 `trap handle_signal EXIT`，handle_signal 负责跑
post_test（机器的清理动作）。用例一旦再写 `trap '...' EXIT`，框架的 EXIT trap 就被
覆盖，run_test 非 0 退出时 post_test 整段不执行，磁盘/挂载/服务状态泄漏到后续用例。

规则：
  TO001 error  testcases/**/*.sh 出现 `trap … EXIT`
               正则只匹配含 EXIT 的 trap，所以 `trap … ERR/DEBUG/RETURN` 不会命中
               （自测里各有一条正例与反例）。
  TO000 error  扫描文件数为 0（--root/--rev 指错时最常见）。没有文件就没有规则可
               跑，等同静默放行，直接判红。

豁免：只允许“测 trap 行为本身”的用例，理由必须在 EXEMPTIONS 里逐条写明。
"""

import argparse
import os
import re
import subprocess
import sys

TRAP_EXIT_RE = re.compile(r"\btrap\b[^;]*\bEXIT\b")

# path（相对仓库根） -> 豁免理由。只允许“用例的被测对象就是 trap 行为”这一类。
EXEMPTIONS = {
    "testcases/function-test-mugen/pkgs-test/bash/oe_test_bash_trap_signals.sh":
        "该用例的被测对象就是 bash trap 语义本身，EXIT trap 写在 bash -c 子进程里并被断言，"
        "不是用来清理当前用例的；它不会覆盖框架的 EXIT trap。",
}


def _iter_worktree(root):
    base = os.path.join(root, "testcases")
    for dirpath, _dirnames, filenames in os.walk(base):
        for name in filenames:
            if not name.endswith(".sh"):
                continue
            full = os.path.join(dirpath, name)
            rel = os.path.relpath(full, root).replace(os.sep, "/")
            try:
                with open(full, "r", encoding="utf-8", errors="replace") as f:
                    yield rel, f.read()
            except OSError as exc:
                print("error: cannot read {0}: {1}".format(rel, exc))
                sys.exit(1)


def _iter_rev(root, rev):
    out = subprocess.run(
        ["git", "-C", root, "ls-tree", "-r", "--name-only", rev, "--", "testcases"],
        check=True, stdout=subprocess.PIPE, universal_newlines=True,
    ).stdout
    for rel in out.splitlines():
        if not rel.endswith(".sh"):
            continue
        blob = subprocess.run(
            ["git", "-C", root, "show", "{0}:{1}".format(rev, rel)],
            check=True, stdout=subprocess.PIPE,
        ).stdout.decode("utf-8", "replace")
        yield rel, blob


def scan(root, rev=None):
    """Return (file_count, hits) where hits is [(path, line_no, text)]."""
    files = _iter_rev(root, rev) if rev else _iter_worktree(root)
    count = 0
    hits = []
    for rel, text in files:
        count += 1
        for line_no, line in enumerate(text.splitlines(), 1):
            stripped = line.strip()
            # 注释不会被执行，说明“不要写 trap EXIT”的注释不是违规。
            if stripped.startswith("#"):
                continue
            if TRAP_EXIT_RE.search(line):
                hits.append((rel, line_no, stripped))
    return count, hits


def main_scan(root, rev=None):
    count, hits = scan(root, rev)
    if count == 0:
        print("TO000 error: scanned 0 shell files under testcases/ (wrong --root/--rev?)")
        return 1
    errors = 0
    exempted = 0
    for rel, line_no, text in hits:
        if rel in EXEMPTIONS:
            exempted += 1
            continue
        errors += 1
        print("TO001 error: {0}:{1}: trap EXIT overrides framework handle_signal and skips post_test".format(rel, line_no))
        print("             {0}".format(text))
    if errors:
        print("check_trap_override: {0} error(s) in {1} file(s) ({2} exempted occurrence(s))".format(errors, count, exempted))
        return 1
    print("check_trap_override: ok ({0} file(s), {1} exempted occurrence(s))".format(count, exempted))
    return 0


def _write_tree(root, files):
    for rel, text in files.items():
        full = os.path.join(root, rel)
        os.makedirs(os.path.dirname(full), exist_ok=True)
        with open(full, "w", encoding="utf-8", newline="\n") as f:
            f.write(text)


def run_self_test():
    import tempfile

    failures = []

    with tempfile.TemporaryDirectory() as tmp:
        _write_tree(tmp, {
            "testcases/selftest/oe_test_override.sh":
                "#!/usr/bin/bash\n"
                "trap 'echo x' EXIT\n",
        })
        rc = main_scan(tmp)
        if rc == 0:
            failures.append("positive case (`trap 'echo x' EXIT`) was not reported")
        else:
            print("ok(selftest): trap EXIT reported")

    with tempfile.TemporaryDirectory() as tmp:
        _write_tree(tmp, {
            "testcases/selftest/oe_test_err.sh":
                "#!/usr/bin/bash\n"
                "trap 'echo x' ERR\n",
        })
        rc = main_scan(tmp)
        if rc != 0:
            failures.append("negative case (`trap 'echo x' ERR`) was reported")
        else:
            print("ok(selftest): trap ERR allowed")

    if failures:
        for failure in failures:
            print("FAIL: " + failure)
        print("self-test failed")
        return 1
    print("self-test passed")
    return 0


def main():
    parser = argparse.ArgumentParser(description="reject `trap ... EXIT` in testcases: it overrides common_lib's rescue path")
    parser.add_argument("--root", help="repository root (defaults to the script's repository)")
    parser.add_argument("--rev", help="scan the tree of a git revision instead of the worktree")
    parser.add_argument("--self-test", action="store_true", help="run built-in positive/negative self tests")
    args = parser.parse_args()

    root = args.root or os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
    if args.self_test:
        return run_self_test()
    return main_scan(root, args.rev)


if __name__ == "__main__":
    sys.exit(main())
