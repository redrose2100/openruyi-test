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

 @Desc : 守卫 mugen 框架三分支（mugen / os / openruyi）同一套：mugen.sh、runoet.sh、
          libs/** 在三条分支上的 blob 必须逐位相等。框架级修复只落一条分支，会在另
         一条分支上以旧逻辑重新出现（makecache 超时兜底、EXECUTE_T 解析都是这么丢的），
         所以把「三列 blob 相等」做成门禁，而不是靠人记。

比较范围只写顶层路径前缀（mugen.sh、runoet.sh、libs/），具体文件清单每次运行从三条
分支各自的树里动态取（git ls-tree）。源码里没有任何文件名白名单：新增/删除的框架文件
自动进入比较，守卫不会退化成「只认某几个文件」的假绿。

退出码：
  0  三列 blob 全等
  1  存在不一致
  2  用法错误 / 分支解析失败 / git 调用失败

输出：默认只打印不一致的行，一行一个文件，列固定为
「文件 | mugen | os | openruyi | 谁落后」；--all 时额外打印全部被比较文件。
「谁落后」由 blob 在哪些分支出现来判定：mugen 是规范分支，blob 与 mugen 不同的分支
即落后；三个 blob 互不相同（无任何两条分支共享）时标「三方互异」，不猜方向。
"""

import argparse
import contextlib
import io
import os
import shutil
import subprocess
import sys
import tempfile
import time
import unicodedata
from collections import OrderedDict

DEFAULT_BRANCHES = ("mugen", "os", "openruyi")

# 只给顶层路径前缀；文件清单动态取自各分支的树，不写文件名清单
FRAMEWORK_PREFIXES = ("mugen.sh", "runoet.sh", "libs/")

# 不一致时等待 CI 的 ref 快照传播后重读：3 次尝试，只在失败后 sleep，
# 最后一次失败不再 sleep（最坏 2×60s）。FRAMEWORK_SYNC_RETRY=0 只读一次。
SYNC_ATTEMPTS = 3
SYNC_RETRY_DELAY_SECONDS = 60

# 远端优先：CI 只看得到远端引用，本地分支停在旧头时拿它比对，会静默给出过期结论。
# 远端都不可达才退回本地分支；任何退化都打 WARN，但继续比较（离线要能跑）。
REF_CANDIDATES = (
    "origin/%s",
    "gitlab/%s",
)
LOCAL_REF_PATTERN = "refs/heads/%s"

# 同一条 WARN 每次运行只打一次：不一致时会重试解析 ref，避免刷屏
WARNED = set()

MISSING = "(missing)"


class GitError(RuntimeError):
    """git 调用失败（不是「不一致」）。"""


def git(*args):
    proc = subprocess.run(
        ("git",) + args,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
    )
    if proc.returncode != 0:
        err = proc.stderr.decode("utf-8", "replace").strip()
        raise GitError("git %s failed (rc=%s): %s" % (" ".join(args), proc.returncode, err))
    return proc.stdout.decode("utf-8", "replace")


def warn(message):
    if message in WARNED:
        return
    WARNED.add(message)
    print(message, file=sys.stderr)


def commit_sha(ref):
    """ref 指向的 commit sha；不可达返回 None。"""
    proc = subprocess.run(
        ("git", "rev-parse", "--verify", "--quiet", ref + "^{commit}"),
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
    )
    if proc.returncode != 0:
        return None
    return proc.stdout.decode("utf-8", "replace").strip()


def resolve_ref(name):
    """把分支名解析成可在 ls-tree 里用的 ref，失败抛 GitError。

    远端优先（origin -> gitlab），远端都不可达才退回本地分支。远端与本地
    不一致、或退回本地时打 WARN：否则本地分支停在旧头，守卫会拿旧树比对
    却报告成「某分支落后」。
    """
    local_ref = LOCAL_REF_PATTERN % name
    local_sha = commit_sha(local_ref)
    remote = None
    for pattern in REF_CANDIDATES:
        ref = pattern % name
        sha = commit_sha(ref)
        if sha is not None:
            remote = (ref, sha)
            break

    if remote is None:
        if local_sha is None:
            raise GitError(
                "cannot resolve branch %r (tried %s)"
                % (
                    name,
                    ", ".join(
                        pattern % name
                        for pattern in REF_CANDIDATES + (LOCAL_REF_PATTERN,)
                    ),
                )
            )
        warn(
            "WARN comparing local refs, remote unreachable: %s @ %s"
            % (local_ref, local_sha[:12])
        )
        return local_ref

    ref, sha = remote
    if local_sha is not None and local_sha != sha:
        warn(
            "WARN ref out of date: %s=%s %s=%s"
            % (local_ref, local_sha[:12], ref, sha[:12])
        )
    return ref


def tree_blobs(ref):
    """返回 ref 树里框架范围内的全部文件 -> blob sha。"""
    out = git("ls-tree", "-r", "-z", ref, "--", *FRAMEWORK_PREFIXES)
    blobs = OrderedDict()
    for entry in out.split("\0"):
        if not entry:
            continue
        meta, path = entry.split("\t", 1)
        mode, objtype, sha = meta.split()
        # 子模块（160000）不是文件内容，跳过
        if mode == "160000" or objtype != "blob":
            continue
        blobs[path] = sha
    return blobs


def collect_rows(branches):
    """读取一次分支 ref、框架文件清单与 blob 矩阵。"""
    refs = OrderedDict((branch, resolve_ref(branch)) for branch in branches)
    blobs = OrderedDict((branch, tree_blobs(refs[branch])) for branch in branches)
    paths = sorted(set().union(*(blobs[branch] for branch in branches)))
    rows = [
        (path, OrderedDict((branch, blobs[branch].get(path)) for branch in branches))
        for path in paths
    ]
    return refs, paths, rows


def retry_enabled():
    value = os.environ.get("FRAMEWORK_SYNC_RETRY", "1").strip().lower()
    return value not in ("", "0", "false", "no", "off")


def retry_delay_seconds():
    # 默认 60s；允许测试用环境变量缩短，不改变生产默认值
    return int(os.environ.get("FRAMEWORK_SYNC_RETRY_DELAY", str(SYNC_RETRY_DELAY_SECONDS)))


def display_width(text):
    return sum(2 if unicodedata.east_asian_width(ch) in ("W", "F") else 1 for ch in text)


def pad(text, width):
    return text + " " * (width - display_width(text))


def short(branch):
    """表格与判定里只显示分支短名（gitlab/mugen -> mugen）。"""
    return branch.rsplit("/", 1)[-1]


def classify(branches, row):
    """按 blob 在哪些分支出现，返回（谁落后文本, 落后分支列表）。

    branches[0] 是规范分支（mugen）。它持有独有 blob 时，另外两条分支落后；
    它的 blob 与某条分支共享时，剩下的那条分支落后；三个 blob 互不相同则
    无共同 blob，标三方互异，不猜方向。
    """
    values = [row[branch] for branch in branches]
    missing = [branch for branch in branches if row[branch] is None]
    if missing:
        return "文件缺失: %s" % "/".join(short(branch) for branch in missing), missing
    if len(set(values)) == 3:
        return "%s/%s/%s 三方互异" % tuple(short(branch) for branch in branches), []

    holders = OrderedDict()
    for branch in branches:
        holders.setdefault(row[branch], []).append(branch)
    groups = sorted(holders.values(), key=len)
    odd = groups[0]
    shared = [group for group in groups if len(group) > 1]
    if not shared or len(odd) != 1:
        return "不一致（无法判定方向）", []
    if odd == [branches[0]]:
        return "%s 独有；%s 落后" % (
            short(branches[0]),
            "/".join(short(branch) for branch in shared[0]),
        ), list(shared[0])
    return "%s 落后" % short(odd[0]), list(odd)


def blob_cell(sha):
    return MISSING if sha is None else sha[:8]


def render(branches, rows, show_all):
    """rows: [(path, {branch: sha|None})]，按「文件 | 三列 blob | 谁落后」输出。"""
    divergent = [
        (path, row)
        for path, row in rows
        if len(set(row[branch] for branch in branches)) != 1
    ]
    divergent_paths = {path for path, _ in divergent}
    shown = rows if show_all else divergent
    header = ["文件"] + [short(branch) for branch in branches] + ["谁落后"]
    table = []
    for path, row in shown:
        cells = [path] + [blob_cell(row[branch]) for branch in branches]
        cells.append(classify(branches, row)[0] if path in divergent_paths else "=")
        table.append(cells)

    widths = [display_width(cell) for cell in header]
    for cells in table:
        for index, cell in enumerate(cells):
            widths[index] = max(widths[index], display_width(cell))

    def line(cells):
        return " | ".join(pad(cell, widths[index]) for index, cell in enumerate(cells))

    if not table:
        return divergent
    print(line(header))
    print("-+-".join("-" * width for width in widths))
    for cells in table:
        print(line(cells))
    return divergent


def run_self_test():
    """构造临时仓库，验证 ref 解析远端优先、任何退化都叫。"""
    failures = []
    temp_root = tempfile.mkdtemp(prefix="framework-sync-selftest-")
    original_cwd = os.getcwd()
    original_retry = os.environ.get("FRAMEWORK_SYNC_RETRY")
    os.environ["FRAMEWORK_SYNC_RETRY"] = "0"
    args = ["--branches", "mugen", "os", "openruyi"]

    def check(name, condition, detail):
        if condition:
            print("ok %s" % name)
        else:
            failures.append("%s: %s" % (name, detail))

    def run():
        out, err = io.StringIO(), io.StringIO()
        WARNED.clear()
        with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
            rc = main(args)
        return rc, out.getvalue(), err.getvalue()

    def drop_ref(ref):
        subprocess.run(
            ("git", "update-ref", "-d", ref),
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
        )

    try:
        repo = os.path.join(temp_root, "repo")
        os.makedirs(repo)
        os.chdir(repo)
        git("init", "-q")
        git("config", "user.email", "self-test@example.com")
        git("config", "user.name", "framework-sync-self-test")

        def commit(text, message):
            with open("mugen.sh", "w", encoding="utf-8") as handle:
                handle.write(text)
            git("add", "mugen.sh")
            git("commit", "-q", "-m", message)
            return git("rev-parse", "HEAD").strip()

        older = commit("echo older\n", "older")
        newer = commit("echo newer\n", "newer")

        def same_tree_remote_and_local(sha):
            for branch in ("mugen", "os", "openruyi"):
                git("update-ref", "refs/remotes/origin/" + branch, sha)
                git("update-ref", "refs/heads/" + branch, sha)

        # 1. 本地与 origin 一致：用 origin 的 sha，无任何 WARN
        same_tree_remote_and_local(newer)
        rc, out, err = run()
        check(
            "local matches origin: compare origin, no WARN",
            rc == 0 and not err.strip() and ("  os = %s (origin/os)" % newer) in out,
            "rc=%s stderr=%r stdout=%r" % (rc, err, out),
        )

        # 2. origin 不存在、gitlab 在：用 gitlab，无 ref-out-of-date WARN
        drop_ref("refs/remotes/origin/os")
        git("update-ref", "refs/remotes/gitlab/os", newer)
        rc, out, err = run()
        check(
            "origin missing: use gitlab, no stale WARN",
            rc == 0
            and ("  os = %s (gitlab/os)" % newer) in out
            and "ref out of date:" not in err,
            "rc=%s stderr=%r stdout=%r" % (rc, err, out),
        )

        # 3. 两个远端都不存在：退回本地，必须叫
        drop_ref("refs/remotes/gitlab/os")
        rc, out, err = run()
        local_warn = (
            "WARN comparing local refs, remote unreachable: refs/heads/os @ %s"
            % newer[:12]
        )
        check(
            "remote unreachable: fall back to local with WARN",
            rc == 0
            and local_warn in err
            and ("  os = %s (refs/heads/os)" % newer) in out,
            "rc=%s stderr=%r stdout=%r" % (rc, err, out),
        )

        # 4. 本地落后 origin 一个 commit：必须叫，结论仍取 origin
        git("update-ref", "refs/remotes/origin/os", newer)
        git("update-ref", "refs/heads/os", older)
        rc, out, err = run()
        stale_warn = (
            "WARN ref out of date: refs/heads/os=%s origin/os=%s"
            % (older[:12], newer[:12])
        )
        print("---- self-test: local ref one commit behind origin ----")
        sys.stdout.write(out)
        sys.stdout.write(err)
        print("---- self-test: end ----")
        check(
            "local ref behind origin: WARN and compare origin",
            rc == 0
            and stale_warn in err
            and ("  os = %s (origin/os)" % newer) in out,
            "rc=%s stderr=%r stdout=%r" % (rc, err, out),
        )
    finally:
        os.chdir(original_cwd)
        shutil.rmtree(temp_root, ignore_errors=True)
        if original_retry is None:
            os.environ.pop("FRAMEWORK_SYNC_RETRY", None)
        else:
            os.environ["FRAMEWORK_SYNC_RETRY"] = original_retry

    if failures:
        for failure in failures:
            print("FAIL %s" % failure)
        print("self-test failed")
        return 1
    print("self-test passed")
    return 0


def main(argv=None):
    parser = argparse.ArgumentParser(
        description="检查 mugen / os / openruyi 三条分支的框架文件（mugen.sh、runoet.sh、libs/**）blob 是否全等"
    )
    parser.add_argument(
        "--branches",
        nargs=3,
        metavar=("MUGEN", "OS", "OPENRUYI"),
        default=list(DEFAULT_BRANCHES),
        help="要比较的三条分支，默认 mugen os openruyi",
    )
    parser.add_argument(
        "--all",
        action="store_true",
        help="打印全部被比较文件（默认只打印不一致的行）",
    )
    parser.add_argument(
        "--self-test",
        action="store_true",
        help="运行内置的 ref 解析自测",
    )
    args = parser.parse_args(argv)

    if args.self_test:
        return run_self_test()

    branches = args.branches
    attempts = SYNC_ATTEMPTS if retry_enabled() else 1
    delay = retry_delay_seconds()

    divergent = []
    for attempt in range(1, attempts + 1):
        try:
            refs, paths, rows = collect_rows(branches)
        except GitError as exc:
            print("::error::%s" % exc, file=sys.stderr)
            return 2

        print(
            "框架范围: %s（文件清单动态取自三条分支的树，共 %d 个）"
            % (" ".join(FRAMEWORK_PREFIXES), len(paths))
        )
        for branch in branches:
            print(
                "  %s = %s (%s)"
                % (
                    short(branch),
                    git("rev-parse", refs[branch] + "^{commit}").strip(),
                    refs[branch],
                )
            )
        print("blob 列取前 8 位，比较使用完整 sha")
        print()

        divergent = render(branches, rows, args.all)
        if not divergent:
            print()
            print("OK: %d 个框架文件在 %s 上 blob 全等" % (len(paths), "/".join(branches)))
            return 0
        if attempt >= attempts:
            break
        print(
            "framework sync retry %d/%d, mismatch: %d file(s) different"
            % (attempt, attempts, len(divergent))
        )
        time.sleep(delay)

    print()
    print("不一致文件: %d 个（框架级修复必须三条分支同一套）" % len(divergent))
    lagging_count = OrderedDict((branch, 0) for branch in branches)
    for _, row in divergent:
        for branch in classify(branches, row)[1]:
            lagging_count[branch] += 1
    for branch, count in lagging_count.items():
        if count:
            print("  %s 落后 %d 个文件" % (short(branch), count))
    return 1


if __name__ == "__main__":
    sys.exit(main())
