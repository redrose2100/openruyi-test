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

 @Desc : 守卫 EXECUTE_T 内层宽限的三方一致口径。超时预算拆成两层时钟后，
         数字之间是有关系的（startup + inner + KILL_GRACE + margin <= outer），
         任何一处被单独改动都会让外层的 90s 变成假的，所以把关系做成门禁：

           1. mugen.sh 的内层默认值必须是 15（EXECUTE_T_GRACE_DEFAULT，或
              EXECUTE_T 回退默认 15），且注释里写明外层 90 与那条不等式。
           2. export SLEEP_WAIT_KILL_GRACE=30 必须在 sleep_wait 的调用点之前执行。
           3. 超时日志模板必须同时含 EXECUTE_T=、grace_used=、deadline=、
              startup_overhead_mugen=。
           4. sleep_wait.py 的默认值必须与 mugen.sh 导出的值相同，不同就报出
              「声明值 / 默认值」两个数字，绝不静默通过。
           5. mugen.sh 在三条分支上 blob 全等（复用 check_framework_sync.py 的
              ref 解析与 ls-tree，不复制那份逻辑）。

关于取值来源（2026-12-22 修正）：六条检查一律按 check_framework_sync 的
`resolve_branch()` 拿到**实时远端 sha**，再用 `git show <sha>:<path>` 读文件。
2026-12-22 之前这里读的是字面分支名（`git show mugen:mugen.sh`），即本地分支：
本地头过期会比对旧树，干净 checkout 上三条本地分支都不存在则直接 rc=2，两种都是
「门禁看起来在跑、实际判的是别的东西」。

关于错误分级（同上修正）：解析不到分支 = FAIL(unreachable)，rc=1，与
check_framework_sync 同口径；脚本自身异常 = rc=2，且必须打印异常类型与首行。
历史缺陷是第 5 条调用了已改名的 `sync.resolve_ref`，于是每次运行都
`AttributeError` —— 输出看起来像一次失败，实际是崩在报错上，门禁等于没执行。

退出码：0 全部通过；1 有不通过项；2 用法/仓库解析失败或脚本自身异常。
"""

import argparse
import os
import re
import subprocess
import sys

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
REPO_ROOT = os.path.dirname(os.path.dirname(SCRIPT_DIR))

# 默认口径：三条分支都是同一份 mugen.sh
DEFAULT_BRANCHES = ("mugen", "os", "openruyi")

INNER_GRACE = 15
OUTER_GRACE = 90
STARTUP_OVERHEAD = 29
KILL_GRACE = 30
MARGIN = 15

LOG_FIELDS = ("EXECUTE_T=", "grace_used=", "deadline=", "startup_overhead_mugen=")

MUGEN_SH = "mugen.sh"
SLEEP_WAIT = "libs/locallibs/sleep_wait.py"


class Fail(RuntimeError):
    """检查不通过（不是脚本自身错误）。"""


class Unreachable(Fail):
    """取不到分支的实时 sha：fail-closed，但报 FAIL(unreachable) 以便与断言失败区分。"""


def sh(*args):
    proc = subprocess.run(args, cwd=REPO_ROOT, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    if proc.returncode != 0:
        raise RuntimeError(
            "%s failed (rc=%s): %s"
            % (" ".join(args), proc.returncode, proc.stderr.decode("utf-8", "replace").strip())
        )
    return proc.stdout.decode("utf-8", "replace")


def sync_module():
    """运行时导入同目录的 check_framework_sync（路径依赖，不能放文件头）。"""
    sys.path.insert(0, SCRIPT_DIR)
    import check_framework_sync  # noqa: E402

    return check_framework_sync


_RESOLVED = {}


def resolve(branch):
    """分支名 -> 实时远端 sha。取不到按 Unreachable 抛出（rc=1，不是崩溃）。

    一次运行内缓存：六条检查用的是同一个快照，重复问远端只会把一次判定拉长到分钟级。
    """
    if branch in _RESOLVED:
        return _RESOLVED[branch]
    sync = sync_module()
    try:
        resolved = sync.resolve_branch(branch)
    except sync.Unreachable as exc:
        raise Unreachable("%s: %s" % (branch, exc))
    except sync.GitError as exc:  # 解析过程中的 git 失败同属"取不到"
        raise Unreachable("%s: %s" % (branch, exc))
    _RESOLVED[branch] = resolved.sha
    return resolved.sha


def show(sha, path):
    return sh("git", "show", "%s:%s" % (sha, path))


def mugen_sh(ref):
    return show(ref, MUGEN_SH)


def sleep_wait_py(ref):
    return show(ref, SLEEP_WAIT)


def line_of(text, pattern):
    """返回第一个匹配 pattern 的行号（1 起），没有返回 None。"""
    for number, line in enumerate(text.splitlines(), 1):
        if re.search(pattern, line):
            return number
    return None


def check_inner_grace(text):
    match = re.search(r"^EXECUTE_T_GRACE_DEFAULT=(\d+)$", text, re.M)
    if match is None:
        raise Fail("mugen.sh 里找不到 EXECUTE_T_GRACE_DEFAULT=<n>")
    if int(match.group(1)) != INNER_GRACE:
        raise Fail(
            "内层宽限默认值是 %s，应为 %s（EXECUTE_T_GRACE_DEFAULT）"
            % (match.group(1), INNER_GRACE)
        )
    fallback = re.search(r"EXECUTE_T_GRACE:-.*EXECUTE_T_GRACE_DEFAULT\}", text)
    if fallback is None:
        raise Fail("EXECUTE_T_GRACE 的覆盖/回退没走 EXECUTE_T_GRACE_DEFAULT")
    return "内层默认 %ss（EXECUTE_T_GRACE_DEFAULT，环境变量可覆盖）" % INNER_GRACE


def check_comment_budget(text):
    """注释必须写明外层 90 与 startup+inner+KILL_GRACE+margin <= outer。"""
    missing = []
    if not re.search(r"outer\s*90|外层\s*90|outer 90", text):
        missing.append("外层 90（outer grace）")
    if not re.search(
        r"startup\(%d\)\s*\+\s*inner\(%d\)\s*\+\s*KILL_GRACE\(%d\)\s*\+\s*margin\(%d\)\s*<=\s*%d"
        % (STARTUP_OVERHEAD, INNER_GRACE, KILL_GRACE, MARGIN, OUTER_GRACE),
        text,
    ):
        missing.append(
            "不等式 startup(%d) + inner(%d) + KILL_GRACE(%d) + margin(%d) <= %d"
            % (STARTUP_OVERHEAD, INNER_GRACE, KILL_GRACE, MARGIN, OUTER_GRACE)
        )
    if missing:
        raise Fail("注释没写清预算关系，缺：%s" % "、".join(missing))
    return "注释写明外层 90 与 29+15+30+15<=90 的预算关系"


def check_kill_grace_order(text):
    pin = re.search(r"^export SLEEP_WAIT_KILL_GRACE=(\d+)$", text, re.M)
    if pin is None:
        raise Fail("找不到顶层 `export SLEEP_WAIT_KILL_GRACE=<n>`")
    exported = int(pin.group(1))
    if exported != KILL_GRACE:
        raise Fail("导出的 SLEEP_WAIT_KILL_GRACE 是 %s，预算按 %s 算" % (exported, KILL_GRACE))
    pin_line = line_of(text, r"^export SLEEP_WAIT_KILL_GRACE=\d+$")
    call_line = line_of(text, r"\bSLEEP_WAIT\s+\"?\$\{?TIMEOUT")
    if call_line is None:
        raise Fail("找不到 SLEEP_WAIT \"$TIMEOUT\" 调用点")
    if not pin_line < call_line:
        raise Fail(
            "export 在第 %s 行，晚于第一个 SLEEP_WAIT 调用点（第 %s 行）；"
            "sleep_wait.py 启动时读环境，晚 export 无效" % (pin_line, call_line)
        )
    return "export 在第 %s 行，早于 SLEEP_WAIT 调用点第 %s 行（按执行顺序判定）" % (
        pin_line,
        call_line,
    )


def function_body(text, name):
    """截出 `function name() { ... }` 的函数体（到行首的 } 为止）。"""
    start = re.search(r"^function %s\(\) \{$" % re.escape(name), text, re.M)
    if start is None:
        raise Fail("找不到函数 %s()" % name)
    body = text[start.end():]
    end = re.search(r"^\}$", body, re.M)
    if end is None:
        raise Fail("函数 %s() 没有闭合" % name)
    return body[: end.start()]


def check_log_fields(text):
    """超时日志行由 log_case_timeout 拼出来：字段可能在 LOG_WARN 模板里，也可能在
    追加的片段里，所以按函数体判定，而不是只认那一行字符串字面量。"""
    body = function_body(text, "log_case_timeout")
    if "The case execution timeout." not in body:
        raise Fail("log_case_timeout 不再打印 \"The case execution timeout.\"")
    missing = [field for field in LOG_FIELDS if field not in body]
    if missing:
        raise Fail("超时日志缺字段：%s" % "、".join(missing))
    return "超时日志含 %s（log_case_timeout 函数体）" % "、".join(
        field.rstrip("=") for field in LOG_FIELDS
    )


def check_sleep_wait_default(text, exported):
    match = re.search(
        r'KILL_GRACE_SECONDS\s*=\s*int\(\s*os\.environ\.get\(\s*"SLEEP_WAIT_KILL_GRACE"\s*,\s*"(\d+)"\s*\)\s*\)',
        text,
    )
    if match is None:
        raise Fail("sleep_wait.py 里解析不到 SLEEP_WAIT_KILL_GRACE 的默认值")
    declared = int(match.group(1))
    if declared != exported:
        raise Fail(
            "sleep_wait.py 默认 %ss 与 mugen.sh 导出的 %ss 不一致（声明值/默认值）"
            % (exported, declared)
        )
    return "sleep_wait.py 默认 %ss 与导出值一致" % declared


def check_blob_equality(refs, path=MUGEN_SH):
    """refs: 分支名 -> 已解析的 sha（或任意 tree-ish）。复用 check_framework_sync 的
    tree_blobs，不复制那份逻辑。"""
    sync = sync_module()
    blobs = {branch: sync.tree_blobs(ref).get(path) for branch, ref in refs.items()}
    values = list(blobs.values())
    if any(value is None for value in values):
        raise Fail("有分支的树里没有 %s：%s" % (path, blobs))
    if len(set(values)) != 1:
        raise Fail("%s blob 不一致：%s" % (path, blobs))
    return "%s blob %s 在 %s 上全等" % (path, values[0][:8], "/".join(refs))


def check_outside_repo():
    """把脚本自身拷到临时非 git 目录执行，要求退出码非 0（2 = 用法/仓库解析失败）。

    断言的是退出码而不是输出文案：文案会变，静默通过则一定让门禁失效。
    同时核对它确实报出了 git 错误原文，避免"随便非零退出"也算过。
    """
    import shutil
    import tempfile

    with tempfile.TemporaryDirectory() as tmp:
        copy = os.path.join(tmp, "check_exect_grace.py")
        shutil.copyfile(os.path.abspath(__file__), copy)
        # 同目录的 check_framework_sync.py 必须一起放：少了它只会得到
        # ModuleNotFoundError，那证不了"非 git 目录会 fail-closed"。
        shutil.copyfile(
            os.path.join(SCRIPT_DIR, "check_framework_sync.py"),
            os.path.join(tmp, "check_framework_sync.py"),
        )
        proc = subprocess.run(
            [sys.executable, copy, "--branches", "mugen", "os", "openruyi"],
            cwd=tmp,
            stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT,
            timeout=300,
        )
        output = proc.stdout.decode("utf-8", "replace")
    if proc.returncode == 0:
        raise Fail("在非 git 目录执行时退出码为 0（输出尾部 %r）：门禁会静默失效" % output[-160:])
    # git 对"当前目录不是仓库"有两种原文：解析仓库时说 not a git repository，
    # 解析 remote 名时说 '<name>' does not appear to be a git repository。两种都算
    # 报出了原文；只认一种会让门禁在 git 改文案时假红。
    if not re.search(r"(not a git repository|does not appear to be a git repository)", output):
        raise Fail("非 git 目录执行虽非零退出，但没有报出 git 错误原文：%r" % output[-160:])
    return "非 git 目录执行被拒（rc=%d，报出 git 错误原文）" % proc.returncode


def run(branches):
    refs = {branch: resolve(branch) for branch in branches}
    canonical = refs[branches[0]]
    print("refs: %s" % ", ".join("%s=%s" % (b, refs[b][:12]) for b in branches))

    text = mugen_sh(canonical)
    results = [check_inner_grace(text), check_comment_budget(text)]

    pin = re.search(r"^export SLEEP_WAIT_KILL_GRACE=(\d+)$", text, re.M)
    results.append(check_kill_grace_order(text))
    results.append(check_log_fields(text))
    results.append(check_sleep_wait_default(sleep_wait_py(canonical), int(pin.group(1))))
    results.append(check_blob_equality(refs))
    return results


def move_pin_after_call(text):
    """把 export 行挪到 SLEEP_WAIT 调用点之后，用来做反例。"""
    pin = "export SLEEP_WAIT_KILL_GRACE=30\n"
    index = text.index(pin)
    text = text[:index] + text[index + len(pin):]
    call = re.search(r".*SLEEP_WAIT\s+\"?\$\{?TIMEOUT.*\n", text)
    return text[: call.end()] + pin + text[call.end():]


def differing_tree(path=MUGEN_SH):
    """造一个只在该文件上与 HEAD 不同的树对象，作为"blob 不同"的反例输入。

    用 hash-object -w + mktree 在本地对象库里造，不依赖历史深度：CI 的 checkout
    是 fetch-depth 1，`HEAD~1` 这类旧提交根本不存在，拿它当反例会假通过。
    """
    head = sh("git", "rev-parse", "HEAD").strip()
    original = show(head, path)
    variant = original + "\n# blob-equality self-test variant\n"
    proc = subprocess.run(
        ("git", "hash-object", "-w", "--stdin"),
        cwd=REPO_ROOT,
        input=variant.encode("utf-8"),
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
    )
    if proc.returncode != 0:
        raise RuntimeError("git hash-object failed: %s" % proc.stderr.decode("utf-8", "replace")[:200])
    new_blob = proc.stdout.decode("utf-8", "replace").strip()

    listing = sh("git", "ls-tree", head).splitlines()
    rows = []
    replaced = False
    for line in listing:
        meta, name = line.split("\t", 1)
        mode, objtype, sha = meta.split()
        if name == path:
            sha = new_blob
            replaced = True
        rows.append("%s %s %s\t%s" % (mode, objtype, sha, name))
    if not replaced:
        raise RuntimeError("HEAD 的顶层里没有 %s，无法造反例" % path)
    proc = subprocess.run(
        ("git", "mktree"),
        cwd=REPO_ROOT,
        input=("\n".join(rows) + "\n").encode("utf-8"),
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
    )
    if proc.returncode != 0:
        raise RuntimeError("git mktree failed: %s" % proc.stderr.decode("utf-8", "replace")[:200])
    return proc.stdout.decode("utf-8", "replace").strip()


def run_python(args, cwd=None, env=None):
    proc = subprocess.run(
        [sys.executable, os.path.abspath(__file__)] + list(args),
        cwd=cwd or REPO_ROOT,
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
        timeout=1200,
        env=env,
    )
    return proc.returncode, proc.stdout.decode("utf-8", "replace")


def self_test_unreachable():
    """反例 a：不存在的远端分支 -> rc=1 且含 FAIL(unreachable)，且不是崩溃。"""
    code, output = run_python(["--branches", "no-such-branch-zzz", "os", "openruyi"])
    print("     " + " / ".join(output.strip().splitlines()[-2:]))
    if code != 1:
        raise Fail("不存在的分支应 rc=1，实际 rc=%d" % code)
    if "FAIL(unreachable)" not in output:
        raise Fail("不存在的分支没有输出 FAIL(unreachable)：%r" % output[-200:])
    if "AttributeError" in output:
        raise Fail("不存在的分支走到 AttributeError（崩溃而不是判红）")
    return True


def self_test_clean_checkout():
    """反例 b（行为正例）：干净 checkout —— 本地没有 mugen/os/openruyi 三条分支，
    仍须能靠远端取值并通过。造一个只有 origin 远端、无分支的临时仓库来模拟。"""
    import shutil
    import tempfile

    with tempfile.TemporaryDirectory() as tmp:
        subprocess.run(("git", "init", "-q", tmp), stdout=subprocess.PIPE, stderr=subprocess.PIPE, check=True)
        scripts = os.path.join(tmp, ".github", "scripts")
        os.makedirs(scripts)
        for name in ("check_exect_grace.py", "check_framework_sync.py"):
            shutil.copyfile(os.path.join(SCRIPT_DIR, name), os.path.join(scripts, name))
        subprocess.run(
            ("git", "-C", tmp, "remote", "add", "origin", REPO_ROOT),
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            check=True,
        )
        local = subprocess.run(
            ("git", "-C", tmp, "branch", "--list", "mugen", "os", "openruyi"),
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
        ).stdout.decode("utf-8", "replace").strip()
        if local:
            raise Fail("临时仓库里意外存在本地分支：%r" % local)
        env = dict(os.environ)
        env["FRAMEWORK_SYNC_AUTO_FETCH"] = "1"
        code, output = run_python([], cwd=tmp, env=env)
    print("     " + " / ".join(output.strip().splitlines()[-2:]))
    if code != 0:
        raise Fail("无本地分支的干净仓库应能取值通过，实际 rc=%d：%r" % (code, output[-300:]))
    return True


def self_test_blob_differs():
    """反例 c：一条分支的 mugen.sh blob 与另两条不同 -> 第 5 条必须红。"""
    refs = {branch: resolve(branch) for branch in DEFAULT_BRANCHES}
    names = list(refs)
    refs[names[0]] = differing_tree()
    try:
        check_blob_equality(refs)
    except Fail as exc:
        print("     %s" % exc)
        return True
    raise Fail("blob 不同的反例居然通过（断言恒真）：%s" % refs)


def run_self_test():
    """反例必须失败、正例必须通过：证明每条断言都不是恒真。"""
    head = sh("git", "rev-parse", "HEAD").strip()
    real = mugen_sh(head)
    sleep_wait = sleep_wait_py(head)
    failures = []

    def expect_pass(name, func):
        try:
            res = func()
        except Fail as exc:
            failures.append("%s 正例被拒：%s" % (name, exc))
            return
        print("ok   正例通过：%s%s" % (name, "（%s）" % res if isinstance(res, str) else ""))

    def expect_fail(name, func):
        try:
            func()
        except Fail:
            print("ok   反例被拒：%s" % name)
            return
        failures.append("%s 反例居然通过（断言恒真）" % name)

    expect_pass("inner_grace", lambda: check_inner_grace(real))
    expect_fail(
        "EXECUTE_T_GRACE_DEFAULT=45",
        lambda: check_inner_grace(real.replace("EXECUTE_T_GRACE_DEFAULT=15", "EXECUTE_T_GRACE_DEFAULT=45")),
    )
    expect_pass("comment_budget", lambda: check_comment_budget(real))
    expect_fail(
        "注释缺不等式",
        lambda: check_comment_budget(
            real.replace("startup(29) + inner(15) + KILL_GRACE(30) + margin(15) <= 90", "")
        ),
    )
    expect_pass("kill_grace_order", lambda: check_kill_grace_order(real))
    expect_fail("export 晚于 SLEEP_WAIT 调用", lambda: check_kill_grace_order(move_pin_after_call(real)))
    expect_pass("log_fields", lambda: check_log_fields(real))
    expect_fail(
        "日志缺 startup_overhead_mugen",
        lambda: check_log_fields(real.replace("startup_overhead_mugen=", "overhead=")),
    )
    expect_pass("sleep_wait_default", lambda: check_sleep_wait_default(sleep_wait, 30))
    expect_fail(
        "sleep_wait 默认 20 vs 导出 30",
        lambda: check_sleep_wait_default(sleep_wait.replace('get("SLEEP_WAIT_KILL_GRACE", "30")', 'get("SLEEP_WAIT_KILL_GRACE", "20")'), 30),
    )

    # 取不到仓库/文件必须是非零退出：门禁在非 git 目录里静默通过等于失效。
    # 这是正例（要求"被拒"这一行为成立），不是反例。
    expect_pass("非 git 目录执行 rc!=0", check_outside_repo)
    # a / b / c：分支解析与 blob 比较的两类历史缺陷各有一条反例兜住。
    expect_pass("不存在的分支 -> FAIL(unreachable)", self_test_unreachable)
    expect_pass("干净 checkout（无本地分支）仍能取值", self_test_clean_checkout)
    expect_pass("一条分支 blob 不同 -> 第 5 条红", self_test_blob_differs)

    if failures:
        for failure in failures:
            print("FAIL %s" % failure)
        return 1
    print("check_exect_grace self-test passed")
    return 0


def main(argv=None):
    parser = argparse.ArgumentParser(
        description="检查 EXECUTE_T 内层宽限 15s / outer 90s / KILL_GRACE 30 的口径是否自洽"
    )
    parser.add_argument(
        "--self-test",
        action="store_true",
        help="用当前检出的 mugen.sh/sleep_wait.py 造反例，验证断言不是恒真",
    )
    parser.add_argument(
        "--branches",
        nargs=3,
        metavar=("MUGEN", "OS", "OPENRUYI"),
        default=list(DEFAULT_BRANCHES),
        help="要比较的三条分支，默认 mugen os openruyi（远端优先，与 check_framework_sync 一致）",
    )
    args = parser.parse_args(argv)
    os.chdir(REPO_ROOT)
    if args.self_test:
        return run_self_test()
    try:
        results = run(args.branches)
    except Unreachable as exc:
        print("FAIL(unreachable) %s" % exc)
        return 1
    except Fail as exc:
        print("FAIL %s" % exc)
        return 1
    except Exception as exc:  # 脚本自身异常必须与"判红"区分开
        first = str(exc).splitlines()[0] if str(exc) else ""
        print("::error::%s: %s" % (type(exc).__name__, first), file=sys.stderr)
        return 2
    for line in results:
        print("ok   %s" % line)
    print("check_exect_grace: %d 项全部通过" % len(results))
    return 0


if __name__ == "__main__":
    sys.exit(main())
