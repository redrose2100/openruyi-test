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

实时取值与 fail-closed：
- 每次比较前先 `git ls-remote <remote> refs/heads/<branch>` 取实时 sha，三行
  provenance 形如 `ref=mugen sha=<40位> source=ls-remote time=<ISO8601>`。
- 任一支取不到实时 sha（远端不可达 / 对象不可得）即打印
  `FAIL(unreachable): <分支> <原因>` 并 exit 非 0；绝不退回本地 tracking ref 继续
  给 OK（tracking ref 是上次 fetch 的快照，过期时会静默假绿）。
- 只有显式 `--allow-offline` 才允许退回 tracking ref，结论行改写为
  `OK(OFFLINE, tracking refs): …`。**CI 不得传 --allow-offline**。
- provenance 的 `remote=` 是实际问的 remote；本地路径会标成 `remote=local:<path>`
  并默认 exit 2（source=ls-remote 只说明怎么问，不说明问的是谁）。
  只有显式 `--allow-local` 才放行，结论行改写为 `OK(LOCAL, local remotes): …`。
  **CI 不得传 --allow-local**。
- 失败时逐文件打印 `DIFF <path>  mugen=<blob8>  os=<blob8>  openruyi=<blob8>`，
  一致的文件不打印。
"""

import argparse
import contextlib
import datetime
import io
import os
import re
import shutil
import subprocess
import sys
import tempfile
import time
import unicodedata
from collections import OrderedDict, namedtuple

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

# 实时 sha 只能从远端问：本地 tracking ref 是上次 fetch 的快照，过期时守卫会拿
# 旧树比较并给出 OK（已在 2026-12-21 实测：origin/mugen 停在旧 commit 时得到
# OK: 29 个，真值是 28）。因此默认 fail-closed：任一支取不到实时 sha 就 exit
# 非 0，绝不拿 tracking ref 继续判 OK。只有显式 --allow-offline 才允许退化为
# tracking ref，且结论行会改写为 OK(OFFLINE, tracking refs)，CI 不得传该开关。
REMOTES = ("origin", "gitlab")

# resolve_branch 的结果：比较用的 sha/ref、来源、remote 与取数时间（provenance 用）。
# remote 是 remote= 那一列：本地路径会标成 "local:<path>"，local=True 时默认判红。
Resolved = namedtuple("Resolved", ("sha", "source", "ref", "time", "remote", "local"))

# 同一条 WARN 每次运行只打一次：不一致时会重试解析 ref，避免刷屏
WARNED = set()

MISSING = "(missing)"


class GitError(RuntimeError):
    """git 调用失败（不是「不一致」）。"""


class Unreachable(GitError):
    """取不到某条分支的实时 sha（远端不可达或对象不可得）：fail-closed。"""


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


def ls_remote_sha(remote, branch):
    """问远端要 refs/heads/<branch> 的实时 sha；返回 (sha, 失败原因)。"""
    env = dict(os.environ)
    # 不让 git 在无凭据的远端上等输入，CI/离线场景要快速失败。
    env["GIT_TERMINAL_PROMPT"] = "0"
    refspec = "refs/heads/%s" % branch
    proc = subprocess.run(
        ("git", "ls-remote", remote, refspec),
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        env=env,
    )
    if proc.returncode != 0:
        first = proc.stderr.decode("utf-8", "replace").strip().splitlines()
        detail = first[0] if first else "(no stderr)"
        return None, "git ls-remote %s %s rc=%s: %s" % (remote, refspec, proc.returncode, detail)
    for line in proc.stdout.decode("utf-8", "replace").splitlines():
        parts = line.split()
        if len(parts) == 2 and parts[1] == refspec:
            return parts[0], None
    return None, "git ls-remote %s %s: ref not found" % (remote, refspec)


def fetch_branch(remote, branch):
    """把远端分支拉进对象库（只为 ls-tree 能读到实时 sha 指向的树）。"""
    proc = subprocess.run(
        ("git", "fetch", "-q", "--no-tags", remote, "refs/heads/%s" % branch),
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
    )
    return proc.returncode == 0


def remote_url(remote):
    """remote 名对应的 URL；取不到时退回 remote 名本身。"""
    proc = subprocess.run(
        ("git", "remote", "get-url", remote),
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
    )
    if proc.returncode != 0:
        return remote
    return proc.stdout.decode("utf-8", "replace").strip() or remote


def is_local_remote(url):
    """URL 是否指向本地路径。

    source=ls-remote 只说明用了 ls-remote，不说明问的是谁：origin 指向本地仓时
    sha 是本地分支，照样会被当成"实时远端"。这类 remote 默认判红。
    """
    if url.startswith("file://"):
        return True
    if re.match(r"^[A-Za-z]:[\\/]", url):
        return True
    if url.startswith(("/", "./", "../", ".\\", "..\\")):
        return True
    if "://" in url:
        return False
    head = url.split("/", 1)[0]
    if ":" in head:
        # scp 形态的远端：user@host:path
        return False
    # 既无 scheme 也无 host:path，按本地路径处理
    return True


def auto_fetch_enabled():
    value = os.environ.get("FRAMEWORK_SYNC_AUTO_FETCH", "1").strip().lower()
    return value not in ("", "0", "false", "no", "off")


def resolve_branch(name, allow_offline=False):
    """解析一条分支用于比较，返回 Resolved(sha, source, ref, time)。

    默认 fail-closed：必须从远端 ls-remote 取到实时 sha（source=ls-remote），
    且该 sha 的树在本地可得（必要时自动 fetch）；任一条件不满足就抛
    Unreachable，由调用方打印 FAIL(unreachable) 并以非 0 退出。
    只有 allow_offline=True 才退回本地 tracking ref / 本地分支（source=tracking）。
    """
    now = datetime.datetime.now().astimezone().isoformat(timespec="seconds")
    local_ref = LOCAL_REF_PATTERN % name
    local_sha = commit_sha(local_ref)

    tracking_ref = None
    tracking_sha = None
    for pattern in REF_CANDIDATES:
        ref = pattern % name
        sha = commit_sha(ref)
        if sha is not None:
            tracking_ref, tracking_sha = ref, sha
            break

    reasons = []
    for remote in REMOTES:
        # 总是先取一次远端分支：Actions 的 checkout 只拉触发 ref，本地对象/分支可能
        # 停在旧头；只在「对象缺失」时 fetch 会拿过期本地分支参与比较。
        if auto_fetch_enabled() and not fetch_branch(remote, name):
            warn("WARN fetch failed: git fetch %s refs/heads/%s" % (remote, name))
        live_sha, why = ls_remote_sha(remote, name)
        if live_sha is None:
            reasons.append(why)
            continue
        if commit_sha(live_sha) is None:
            if auto_fetch_enabled():
                fetch_branch(remote, name)
            if commit_sha(live_sha) is None:
                reasons.append(
                    "git ls-remote %s refs/heads/%s -> %s, object not available locally%s"
                    % (
                        remote,
                        name,
                        live_sha[:12],
                        "" if auto_fetch_enabled() else " (auto fetch disabled)",
                    )
                )
                continue
        if tracking_sha is not None and tracking_sha != live_sha:
            warn(
                "WARN ref out of date: %s=%s %s/%s=%s"
                % (tracking_ref, tracking_sha[:12], remote, name, live_sha[:12])
            )
        elif local_sha is not None and local_sha != live_sha:
            warn(
                "WARN local branch out of date: %s=%s %s/%s=%s"
                % (local_ref, local_sha[:12], remote, name, live_sha[:12])
            )
        url = remote_url(remote)
        local = is_local_remote(url)
        return Resolved(
            live_sha,
            "ls-remote",
            live_sha,
            now,
            "local:" + url if local else url,
            local,
        )

    if allow_offline:
        if tracking_sha is not None:
            if local_sha is not None and local_sha != tracking_sha:
                warn(
                    "WARN ref out of date: %s=%s %s=%s"
                    % (local_ref, local_sha[:12], tracking_ref, tracking_sha[:12])
                )
            warn(
                "WARN comparing local tracking refs, remote unreachable: %s @ %s"
                % (tracking_ref, tracking_sha[:12])
            )
            return Resolved(tracking_sha, "tracking", tracking_ref, now, "(none)", False)
        if local_sha is not None:
            warn(
                "WARN comparing local refs, remote unreachable: %s @ %s"
                % (local_ref, local_sha[:12])
            )
            return Resolved(local_sha, "tracking", local_ref, now, "(none)", False)
        reasons.append(
            "no tracking ref or local branch for %r (tried %s)"
            % (
                name,
                ", ".join(pattern % name for pattern in REF_CANDIDATES + (LOCAL_REF_PATTERN,)),
            )
        )

    raise Unreachable(name, "; ".join(reasons))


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


def collect_rows(branches, allow_offline=False):
    """读取一次分支 ref、框架文件清单与 blob 矩阵。"""
    refs = OrderedDict(
        (branch, resolve_branch(branch, allow_offline=allow_offline)) for branch in branches
    )
    blobs = OrderedDict((branch, tree_blobs(refs[branch].ref)) for branch in branches)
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
    """构造临时仓库，验证 fail-closed、--allow-offline 与实时 sha 来源。"""
    failures = []
    temp_root = tempfile.mkdtemp(prefix="framework-sync-selftest-")
    original_cwd = os.getcwd()
    original_retry = os.environ.get("FRAMEWORK_SYNC_RETRY")
    original_auto_fetch = os.environ.get("FRAMEWORK_SYNC_AUTO_FETCH")
    os.environ["FRAMEWORK_SYNC_RETRY"] = "0"
    args = ["--branches", "mugen", "os", "openruyi"]

    def check(name, condition, detail):
        if condition:
            print("ok %s" % name)
        else:
            failures.append("%s: %s" % (name, detail))

    def run(extra=None):
        out, err = io.StringIO(), io.StringIO()
        WARNED.clear()
        with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
            rc = main(args + list(extra or []))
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

        # 1. 无远端：默认 fail-closed；--allow-offline 才用 tracking ref
        same_tree_remote_and_local(newer)
        rc, out, err = run()
        check(
            "no remote: fail-closed",
            rc == 2 and "FAIL(unreachable): mugen" in out,
            "rc=%s stderr=%r stdout=%r" % (rc, err, out),
        )
        rc, out, err = run(["--allow-offline"])
        check(
            "no remote + --allow-offline: OK(OFFLINE) with tracking source",
            rc == 0
            and "OK(OFFLINE, tracking refs):" in out
            and ("ref=os sha=%s source=tracking" % newer) in out
            and "WARN comparing local tracking refs, remote unreachable:" in err,
            "rc=%s stderr=%r stdout=%r" % (rc, err, out),
        )

        # 2. origin 不存在、gitlab tracking 在：默认仍 fail-closed
        drop_ref("refs/remotes/origin/os")
        git("update-ref", "refs/remotes/gitlab/os", newer)
        rc, out, err = run()
        check(
            "only gitlab tracking: still fail-closed",
            rc == 2 and "FAIL(unreachable): mugen" in out,
            "rc=%s stderr=%r stdout=%r" % (rc, err, out),
        )
        rc, out, err = run(["--allow-offline"])
        check(
            "only gitlab tracking + --allow-offline: OFFLINE conclusion",
            rc == 0
            and "OK(OFFLINE, tracking refs):" in out
            and ("ref=os sha=%s source=tracking" % newer) in out,
            "rc=%s stderr=%r stdout=%r" % (rc, err, out),
        )

        # 3. 两个 tracking 都不存在：--allow-offline 才退回本地分支并叫
        drop_ref("refs/remotes/gitlab/os")
        rc, out, err = run(["--allow-offline"])
        local_warn = (
            "WARN comparing local refs, remote unreachable: refs/heads/os @ %s"
            % newer[:12]
        )
        check(
            "unreachable + --allow-offline: local branch fallback with WARN",
            rc == 0
            and local_warn in err
            and ("ref=os sha=%s source=tracking" % newer) in out,
            "rc=%s stderr=%r stdout=%r" % (rc, err, out),
        )

        # 4. --allow-offline 下本地落后 tracking：必须叫，结论取 tracking
        git("update-ref", "refs/remotes/origin/os", newer)
        git("update-ref", "refs/heads/os", older)
        rc, out, err = run(["--allow-offline"])
        stale_warn = (
            "WARN ref out of date: refs/heads/os=%s origin/os=%s"
            % (older[:12], newer[:12])
        )
        check(
            "--allow-offline + local behind tracking: WARN, source=tracking",
            rc == 0
            and stale_warn in err
            and ("ref=os sha=%s source=tracking" % newer) in out,
            "rc=%s stderr=%r stdout=%r" % (rc, err, out),
        )

        # 5. tracking 过期、远端已前进：默认必须不是 OK（比实时 sha 的树）
        bare = os.path.join(temp_root, "bare.git")
        git("init", "-q", "--bare", bare)
        git("update-ref", "refs/heads/mugen", newer)
        git("update-ref", "refs/heads/os", older)
        git("update-ref", "refs/heads/openruyi", older)
        git("remote", "add", "origin", bare)
        git(
            "push",
            "-q",
            "origin",
            "refs/heads/mugen:refs/heads/mugen",
            "refs/heads/os:refs/heads/os",
            "refs/heads/openruyi:refs/heads/openruyi",
        )
        for branch in ("mugen", "os", "openruyi"):
            git("update-ref", "refs/remotes/origin/" + branch, older)
        old_trees = [
            tree_blobs("refs/remotes/origin/" + branch)
            for branch in ("mugen", "os", "openruyi")
        ]
        check(
            "old behaviour (tracking refs) would report OK",
            old_trees[0] == old_trees[1] == old_trees[2],
            "tracking trees differ, stale scenario not built: %r" % (old_trees,),
        )
        rc, out, err = run()
        check(
            "local remote: fail-closed red with remote=local",
            rc == 2 and "FAIL(local-remote):" in out and "remote=local:" in out,
            "rc=%s stderr=%r stdout=%r" % (rc, err, out),
        )
        print("---- self-test: local remote red ----")
        sys.stdout.write(out)
        print("---- self-test: end ----")

        rc, out, err = run(["--allow-local"])
        check(
            "stale tracking + live advanced (--allow-local): not OK",
            rc != 0
            and ("ref=mugen sha=%s source=ls-remote" % newer) in out
            and "remote=local:" in out,
            "rc=%s stderr=%r stdout=%r" % (rc, err, out),
        )
        newer_blob = tree_blobs(newer)["mugen.sh"]
        older_blob = tree_blobs(older)["mugen.sh"]
        check(
            "mismatch prints DIFF with three blobs",
            "DIFF mugen.sh" in out
            and ("mugen=%s" % newer_blob[:8]) in out
            and ("os=%s" % older_blob[:8]) in out
            and ("openruyi=%s" % older_blob[:8]) in out,
            "rc=%s newer=%s older=%s stdout=%r" % (rc, newer_blob[:8], older_blob[:8], out),
        )
        print("---- self-test: stale tracking, live remote advanced (--allow-local) ----")
        sys.stdout.write(out)
        sys.stdout.write(err)
        print("---- self-test: end ----")

        # 6. ls-remote 指向不存在的 remote：fail-closed 且打印原因
        git("remote", "set-url", "origin", os.path.join(temp_root, "missing.git"))
        rc, out, err = run()
        check(
            "unreachable remote: exit non-zero with reason",
            rc == 2 and "FAIL(unreachable):" in out and "git ls-remote origin" in out,
            "rc=%s stderr=%r stdout=%r" % (rc, err, out),
        )
        print("---- self-test: unreachable remote ----")
        sys.stdout.write(out)
        print("---- self-test: end ----")

        # 7. auto fetch 关闭且实时对象不在本地：fail-closed，不退回 tracking
        repo2 = os.path.join(temp_root, "repo2")
        os.makedirs(repo2)
        os.chdir(repo2)
        git("init", "-q")
        git("config", "user.email", "self-test@example.com")
        git("config", "user.name", "framework-sync-self-test")
        git("remote", "add", "origin", bare)
        git("fetch", "-q", "origin", "refs/heads/os")
        for branch in ("mugen", "os", "openruyi"):
            git("update-ref", "refs/remotes/origin/" + branch, older)
        os.environ["FRAMEWORK_SYNC_AUTO_FETCH"] = "0"
        rc, out, err = run()
        check(
            "auto fetch disabled + live object absent: fail-closed",
            rc == 2
            and "FAIL(unreachable): mugen" in out
            and "object not available locally" in out,
            "rc=%s stderr=%r stdout=%r" % (rc, err, out),
        )
        rc, out, err = run(["--allow-offline", "--allow-local"])
        check(
            "auto fetch disabled + offline/local allowed: OFFLINE+LOCAL conclusion",
            rc == 0
            and "OK(OFFLINE+LOCAL, tracking/local refs):" in out
            and "source=tracking" in out,
            "rc=%s stderr=%r stdout=%r" % (rc, err, out),
        )
    finally:
        os.chdir(original_cwd)
        shutil.rmtree(temp_root, ignore_errors=True)
        if original_retry is None:
            os.environ.pop("FRAMEWORK_SYNC_RETRY", None)
        else:
            os.environ["FRAMEWORK_SYNC_RETRY"] = original_retry
        if original_auto_fetch is None:
            os.environ.pop("FRAMEWORK_SYNC_AUTO_FETCH", None)
        else:
            os.environ["FRAMEWORK_SYNC_AUTO_FETCH"] = original_auto_fetch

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
    parser.add_argument(
        "--remote",
        default=None,
        help="只使用该 remote（默认 origin，其次 gitlab）；CI 里内网 gitlab 不可达时用它锁定远端，"
        "provenance 的 remote= 打该 remote 的 URL",
    )
    parser.add_argument(
        "--allow-offline",
        action="store_true",
        help="远端不可达时退回本地 tracking ref（结论行改写为 OK(OFFLINE, tracking refs)）；CI 不得使用",
    )
    parser.add_argument(
        "--allow-local",
        action="store_true",
        help="允许 remote 指向本地路径（provenance 标 remote=local:<path>，结论行改写为 OK(LOCAL, …)）；CI 不得使用",
    )
    args = parser.parse_args(argv)

    if args.self_test:
        return run_self_test()

    global REMOTES, REF_CANDIDATES
    if args.remote:
        # --remote 覆盖候选 remote 的第一项：只问这一家，避免 CI 上内网 gitlab
        # 的 SSH 超时把整个 job 拖住。
        REMOTES = (args.remote,)
        REF_CANDIDATES = ("%s/%%s" % args.remote,)

    branches = args.branches
    attempts = SYNC_ATTEMPTS if retry_enabled() else 1
    delay = retry_delay_seconds()

    divergent = []
    for attempt in range(1, attempts + 1):
        try:
            refs, paths, rows = collect_rows(branches, allow_offline=args.allow_offline)
        except Unreachable as exc:
            print("FAIL(unreachable): %s %s" % (exc.args[0], exc.args[1]))
            return 2
        except GitError as exc:
            print("::error::%s" % exc, file=sys.stderr)
            return 2

        print(
            "框架范围: %s（文件清单动态取自三条分支的树，共 %d 个）"
            % (" ".join(FRAMEWORK_PREFIXES), len(paths))
        )
        for branch in branches:
            info = refs[branch]
            print(
                "ref=%s sha=%s source=%s remote=%s time=%s"
                % (short(branch), info.sha, info.source, info.remote, info.time)
            )
        local_remotes = [
            (branch, refs[branch]) for branch in branches if refs[branch].local
        ]
        if local_remotes and not args.allow_local:
            for branch, info in local_remotes:
                print(
                    "FAIL(local-remote): %s remote=%s (source=ls-remote only says how, not whom)"
                    % (short(branch), info.remote)
                )
            return 2
        print("blob 列取前 8 位，比较使用完整 sha")
        print()

        divergent = render(branches, rows, args.all)
        if not divergent:
            print()
            offline = args.allow_offline and any(
                refs[branch].source == "tracking" for branch in branches
            )
            if offline and args.allow_local:
                print(
                    "OK(OFFLINE+LOCAL, tracking/local refs): %d 个框架文件在 %s 上 blob 全等"
                    % (len(paths), "/".join(branches))
                )
            elif offline:
                print(
                    "OK(OFFLINE, tracking refs): %d 个框架文件在 %s 上 blob 全等"
                    % (len(paths), "/".join(branches))
                )
            elif args.allow_local and local_remotes:
                print(
                    "OK(LOCAL, local remotes): %d 个框架文件在 %s 上 blob 全等"
                    % (len(paths), "/".join(branches))
                )
            else:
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
    for path, row in divergent:
        print(
            "DIFF %s  %s"
            % (
                path,
                "  ".join(
                    "%s=%s" % (short(branch), blob_cell(row[branch]))
                    for branch in branches
                ),
            )
        )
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
