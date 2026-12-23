# -*- coding: utf-8 -*-
"""
 Copyright (c) [2021] Huawei Technologies Co.,Ltd.ALL rights reserved.
 This program is licensed under Mulan PSL v2.
 You can use it according to the terms and conditions of the Mulan PSL v2.
          http://license.coscl.org.cn/MulanPSL2
 THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
 EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
 MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
 See the Mulan PSL v2 for more details.

 @Author  : lemon-higgins
 @email   : lemon.higgins@aliyun.com
 @Date    : 2021-04-22 11:37:36
 @License : Mulan PSL v2
 @Version : 1.0
 @Desc    : 软件包的安装卸载
"""

import os
import re
import sys
import time
import shlex
import subprocess
import tempfile
import argparse
import signal

SCRIPT_PATH = os.path.dirname(os.path.abspath(__file__))
sys.path.append(SCRIPT_PATH)
import mugen_log
import ssh_cmd

# 本地 dnf 命令超时（秒）：dnf 挂起时避免无限等待拖死整个用例会话
DNF_TIMEOUT = 600

# dnf makecache 的内层权威预算：由目标机上的 timeout 执行，到点由目标机
# 自己返回 124。与 install 的 DNF_TIMEOUT 同量级但独立可调；不要小于
# DNF_TIMEOUT，否则慢镜像上会被误杀成"刷新失败 -> exit 1 -> 整批红"。
MAKECACHE_TIMEOUT = 600

# 传输层只做 backstop：必须大于内层预算，先让目标机自己杀掉 makecache 并
# 返回 124，再考虑杀通道；留 60s 余量，避免 143 抢在 124 前面导致
# makecache 还在目标机上占着 rpm 锁。
MAKECACHE_TRANSPORT_TIMEOUT = MAKECACHE_TIMEOUT + 60

# 每台机只刷新一次 dnf 元数据的 sentinel。镜像里的元数据可能早于仓库重建后
# 的 release，按旧 release 请求会 404；刷新成功后落这个文件，后续调用跳过。
DNF_METADATA_SENTINEL = "/tmp/.mugen_dnf_makecache.ok"

# 从 `dnf --assumeno install` 的交易表里抽取「Upgrading:」段中的包名。
#
# 不能用 `grep update`：那是按“仓库名”列做匹配。openRuyi 的仓库叫 Base，
# openEuler 的仓库叫 OS/everything/EPOL，只有极少数场景才叫 update，
# 因此 `grep update` 几乎总是把整个 Upgrading 段筛空，upList 恒为空，
# 随后走 len(upList)==0 分支（该分支没有 `grep -vE <up_alt>` 过滤），
# 于是同一交易中“被升级”的包会被当作“待删依赖”写进 tmpfile，
# 最终由 DNF_REMOVE 执行 `dnf -y remove <pkgs> <depList>` 把系统包卸掉。
# 段名按当前小节标题跟踪，与仓库名无关。
AWK_UPGRADING = (
    r"""awk -v arch="$(uname -m)" '"""
    r"""/^[[:space:]]*(Package|Installing|Upgrading|Downgrading|Removing|Reinstalling"""
    r"""|Replacing|Installing dependencies|Installing weak dependencies)[[:space:]:]*$/"""
    r""" {sec=$0; sub(/[[:space:]:]+$/,"",sec); next} """
    r"""/^[[:space:]]*Transaction (Summary|Test)/ {sec=""; next} """
    r"""sec=="Upgrading" && $0 ~ ("(^|[[:space:]])(" arch "|noarch)([[:space:]]|$)") """
    r"""&& $0 !~ /^[[:space:]]*replacing/ && NF>1 {print $1}'"""
)

# 从 `dnf --assumeno install` 的交易表里抽取“将要新增”的包名：
# Installing / Installing dependencies / Installing weak dependencies 三段，
# 排除已升级(Upgrading)与正在替换(replacing)的条目。
AWK_NEW_PKGS = (
    r"""awk -v arch="$(uname -m)" '"""
    r"""/^[[:space:]]*(Package|Installing|Upgrading|Downgrading|Removing|Reinstalling"""
    r"""|Replacing|Installing dependencies|Installing weak dependencies)[[:space:]:]*$/"""
    r""" {sec=$0; sub(/[[:space:]:]+$/,"",sec); next} """
    r"""/^[[:space:]]*Transaction (Summary|Test)/ {sec=""; next} """
    r"""(sec=="Installing" || sec=="Installing dependencies" """
    r"""|| sec=="Installing weak dependencies") """
    r"""&& $0 ~ ("(^|[[:space:]])(" arch "|noarch)([[:space:]]|$)") """
    r"""&& $0 !~ /^[[:space:]]*replacing/ && NF>1 {print $1}'"""
)


def local_cmd(cmd, conn=None, sudo_password=None, timeout=DNF_TIMEOUT):
    """本地命令执行，带超时保护；非 root 时用 sudo 提权

    Args:
        cmd ([str]): 需要执行的命令
        conn ([class], optional): 建立和远端的连接. Defaults to None.
        sudo_password ([str], optional): 非 root 本地提权密码. Defaults to None.
        timeout ([int], optional): 命令超时（秒）. Defaults to DNF_TIMEOUT.

    Returns:
        [list]: 命令执行后的返回码，命令执行结果
    """
    use_sudo = bool(sudo_password) and hasattr(os, "geteuid") and os.geteuid() != 0
    if use_sudo:
        cmd = "sudo -S -p '' -H sh -c " + shlex.quote(cmd)
    try:
        p = subprocess.Popen(
            cmd,
            stdin=subprocess.PIPE if use_sudo else None,
            stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT,
            text=True,
            shell=True,
            start_new_session=True,
        )
        if use_sudo:
            out, _ = p.communicate(input=sudo_password + "\n", timeout=timeout)
        else:
            out, _ = p.communicate(timeout=timeout)
        return p.returncode, out
    except subprocess.TimeoutExpired:
        # 杀整个进程组（含 dnf 子进程），清 dnf 锁避免"另一个 dnf 实例运行中"假失败
        try:
            os.killpg(os.getpgid(p.pid), signal.SIGKILL)
        except Exception:
            p.kill()
        subprocess.run(
            "pkill -9 dnf; rm -f /var/cache/dnf/*.pid",
            shell=True,
            stderr=subprocess.DEVNULL,
        )
        mugen_log.logging("error", "local cmd timeout(>%ss): %s" % (timeout, cmd))
        return 143, "local cmd timeout"


def _proc_cmdline(pid):
    try:
        with open("/proc/%d/cmdline" % pid, "rb") as f:
            return f.read().replace(b"\0", b" ").decode("utf-8", "replace")
    except Exception:
        return ""


def _proc_ppid(pid):
    try:
        with open("/proc/%d/stat" % pid, "r") as f:
            content = f.read()
        # comm 字段可能含空格/括号，从最后一个 ')' 之后再切分
        fields = content[content.rfind(")") + 2:].split()
        return int(fields[1])
    except Exception:
        return 0


def quit_parent_process(signal_name):
    """向用例主 shell 发送信号（NOPKG -> exit 255，PKGCONFLICT -> exit 247）。

    DNF_INSTALL 用 ``tmpfile2=$(python3 rpm_manage.py ...)`` 调用本脚本，
    命令替换会 fork 出一个 bash 子 shell，os.getppid() 拿到的是这个子 shell，
    它没有安装 SIGRTMIN trap，默认动作是终止——信号因此被吞掉，主用例脚本
    不会 exit 255。结果就是「仓库缺包」被记成用例 failed 而不是 skipped，
    后续命令才以 command not found 失败（报告 159 的 pgrep/docker/pidwait 等）。

    因此若直接父进程与祖父进程是同一个用例脚本（即命令替换子 shell），
    信号改发给祖父进程——真正的用例主 shell。
    """
    parent_pid = os.getppid()
    target_pid = parent_pid
    try:
        grand_pid = _proc_ppid(parent_pid)
        parent_cmd = _proc_cmdline(parent_pid)
        grand_cmd = _proc_cmdline(grand_pid)
        if grand_pid and parent_cmd and parent_cmd == grand_cmd:
            target_pid = grand_pid
    except Exception:
        target_pid = parent_pid
    os.kill(target_pid, signal_name)


# 禁止被 DNF_REMOVE 卸载的系统关键包（精确包名）。
# 这些包一旦被删，测试框架自身依赖的命令（script/ssh/mount/lvm 等）会消失，
# 后续用例会以 rc=127 “command not found”静默失败，整批用例被记为 blocked。
PROTECTED_PKGS = frozenset(
    (
        "util-linux",
        "util-linux-core",
        "util-linux-libs",
        "glibc",
        "bash",
        "coreutils",
        "systemd",
        "systemd-libs",
        "systemd-udev",
        "openssh",
        "openssh-server",
        "openssh-clients",
        "dnf",
        "rpm",
        "python3",
        "python3-libs",
        "shadow",
        "shadow-utils",
        "pam",
        "openssl",
        "openssl-libs",
        "zlib",
        "kernel",
        "kernel-core",
    )
)

# 受保护包的前缀（子包/语言包同样不能删）。
PROTECTED_PREFIXES = (
    "util-linux-",
    "glibc-",
    "systemd-",
    "python3-",
    "openssh-",
    "kernel-",
)


def sanitize_remove_list(tokens):
    """过滤 dnf remove 参数，剔除受保护的系统包与非法 token。

    Args:
        tokens (list): 待传给 `dnf -y remove` 的参数列表

    Returns:
        list: 过滤后的参数列表
    """
    safe = []
    seen = set()
    dropped = []
    for tk in tokens:
        if not tk:
            continue
        # 只接受合法包名；拒绝被误传进来的命令行选项（如 `-x`）与路径。
        # 包名允许字母、数字、`-`、`_`、`.`、`+`、`@`（如 device-mapper-event、
        # libstdc++、pkg@ver）。
        if tk.startswith("-") or "/" in tk or not re.match(
            r"^[A-Za-z0-9_.+@][A-Za-z0-9_.+@-]*$", tk
        ):
            dropped.append(tk)
            continue
        base = tk.split(".")[0]
        if tk in PROTECTED_PKGS or tk in seen:
            if tk in PROTECTED_PKGS:
                dropped.append(tk)
            continue
        if any(base.startswith(p) for p in PROTECTED_PREFIXES):
            dropped.append(tk)
            continue
        seen.add(tk)
        safe.append(tk)
    if dropped:
        mugen_log.logging(
            "warn",
            "skip protected/illegal packages in dnf remove: %s" % " ".join(dropped),
        )
    return safe


MISSING_PACKAGE_MARKERS = (
    "no match for argument",
    "unable to find a match",
    "is not a package file",
    "no package",
)


def is_missing_package(text):
    """dnf/yum 明确表示仓库中找不到包，而不是包存在但安装失败。"""
    if not text:
        return False
    lowered = str(text).lower()
    return any(marker in lowered for marker in MISSING_PACKAGE_MARKERS)


DNF_RETRY_ATTEMPTS = 3

# 元数据过期（仓库重建后旧 release 的 repomd/primary 已 404）的失败特征。
# 命中后必须无视 sentinel 强制刷新一次元数据，再重试安装一次。
DNF_STALE_METADATA_MARKERS = (
    "Status code: 404",
    "All mirrors were tried",
    "Cannot download",
)

DNF_TRANSIENT_MARKERS = (
    "failed to download",
    "cannot download",
    "failed to obtain lock",
    "yum lock",
    "another app is currently holding the lock",
    "timeout",
    "timed out",
    "connection reset",
    "could not resolve",
    "temporary failure",
    "502",
    "503",
    "504",
    "curl error",
)


def is_dnf_conflict(text):
    """dnf 明确表示包冲突，而不是临时下载/锁问题。"""
    if not text:
        return False
    return (
        "conflicts" in text and "cannot install the best candidate for the job" in text
    ) or ("冲突" in text and "无法为该任务安装最佳候选" in text)


def is_stale_metadata_failure(text):
    """判断 dnf 失败是否由过期元数据（旧 release 已 404）导致。"""
    if not text:
        return False
    return any(marker in text for marker in DNF_STALE_METADATA_MARKERS)


def stale_metadata_failed_url(text):
    """从 dnf 输出提取 `Status code: 404 for <URL>` 中的 URL，原样返回。"""
    matched = re.search(r"Status code: 404 for (\S+)", str(text or ""))
    if matched:
        return matched.group(1)
    return ""


def is_transient_dnf_failure(text):
    """判断 dnf 失败是否值得重试；缺包、冲突等确定性错误不重试。"""
    if not text or is_missing_package(text) or is_dnf_conflict(text):
        return False
    lowered = str(text).lower()
    return any(marker in lowered for marker in DNF_TRANSIENT_MARKERS)


def log_dnf_failure(pkgs, exitcode, result):
    """把 dnf 失败输出的末尾写进用例日志，方便定位仓库/锁/磁盘问题。"""
    output = str(result or "")
    lines = output.splitlines()
    tail = "\n".join(lines[-80:]) if lines else "(no dnf output)"
    mugen_log.logging(
        "error",
        "dnf install %s failed rc=%s:\n%s" % (pkgs, exitcode, tail),
    )


def _dnf_makecache_once(func, conn=None, node=1, force=False):
    """在目标机刷新 dnf 元数据，sentinel 命中则跳过.

    Args:
        func: 命令执行函数，签名等价于 func(conn=..., cmd=..., timeout=...)
        conn: 远端连接；本地为 None
        node: 节点号，仅用于日志
        force: True 时无视 sentinel 强制刷新（安装遇 404 后使用）

    Returns:
        [int]: 0 表示元数据可用；非 0 表示刷新失败，调用方必须放弃安装
    """
    sentinel = DNF_METADATA_SENTINEL
    # 一次往返里完成 sentinel 检查、刷新和 touch；marker 行带回刷新耗时。
    refresh_cmd = (
        "t0=$(date +%s); timeout " + str(MAKECACHE_TIMEOUT) + " dnf makecache --refresh; rc=$?; "
        '[ "$rc" -eq 0 ] || exit "$rc"; '
        "touch " + sentinel + "; "
        'echo "MUGEN_DNF_CACHE_REFRESHED $(($(date +%s) - t0))"'
    )
    if force:
        cmd = refresh_cmd
    else:
        cmd = (
            "if [ -e " + sentinel + " ]; then echo MUGEN_DNF_CACHE_HIT; else "
            + refresh_cmd + "; fi"
        )
    started = time.monotonic()
    exitcode, result = func(conn=conn, cmd=cmd, timeout=MAKECACHE_TRANSPORT_TIMEOUT)
    output = str(result or "")
    if exitcode != 0:
        # 三种非 0 分开打：124 = 目标机内层 timeout 到点；143 = 传输层
        # backstop 先到点（余量给少了，目标机 dnf 可能还占着锁）；其余是
        # makecache 自己失败。三种都不能回落到过期元数据继续安装。
        path = "local" if conn is None else "remote"
        if exitcode == 124:
            # 目标机内层 timeout 到点，makecache 已在目标机被收掉。
            mugen_log.logging(
                "error",
                "dnf makecache --refresh timed out after %ss (%s, node %s), metadata still stale"
                % (MAKECACHE_TIMEOUT, path, node),
            )
        elif exitcode == 143:
            # 传输层 backstop 先到点：makecache 可能还在目标机占着 rpm 锁。
            if path == "remote":
                mugen_log.logging(
                    "error",
                    "ssh layer killed makecache; remote dnf may still hold the lock (node %s)"
                    % node,
                )
            else:
                mugen_log.logging(
                    "error",
                    "transport layer killed makecache; local dnf may still hold the lock (node %s)"
                    % node,
                )
        else:
            mugen_log.logging(
                "error",
                "dnf makecache --refresh failed (%s, node %s), refusing to continue with stale metadata"
                % (path, node),
            )
        return exitcode
    if "MUGEN_DNF_CACHE_HIT" in output:
        mugen_log.logging(
            "info", "dnf metadata on node %s already refreshed, skip makecache." % node
        )
        return 0
    matched = re.search(r"MUGEN_DNF_CACHE_REFRESHED\s+(\d+)", output)
    if matched:
        elapsed = int(matched.group(1))
    else:
        elapsed = int(round(time.monotonic() - started))
    mugen_log.logging("info", "dnf makecache --refresh took %ss" % elapsed)
    return 0


def rpm_install(pkgs, node=1, tmpfile=""):
    """安装软件包

    Args:
        pkgs ([str]): 软包包名，"bc" or "bc vim"
        node (int, optional): 节点号. Defaults to 1.
        tmpfile (str, optional): 软件包及其依赖包的缓存文件. Defaults to "".

    Returns:
        [list]: 错误码，安装的包的列表
    """
    if pkgs == "":
        mugen_log.logging("error", "the following arguments are required:pkgs")
        sys.exit(1)

    localtion = os.environ.get("NODE" + str(node) + "_LOCALTION")
    if localtion == "local":
        conn = None

        def func(conn=None, cmd="", timeout=DNF_TIMEOUT):
            local_sudo_pwd = None
            if hasattr(os, "geteuid") and os.geteuid() != 0:
                local_sudo_pwd = os.environ.get("NODE" + str(node) + "_PASSWORD")
            return local_cmd(
                cmd, conn=conn, sudo_password=local_sudo_pwd, timeout=timeout
            )
    else:
        conn = ssh_cmd.pssh_conn(
            os.environ.get("NODE" + str(node) + "_IPV4"),
            os.environ.get("NODE" + str(node) + "_PASSWORD"),
            os.environ.get("NODE" + str(node) + "_SSH_PORT"),
            os.environ.get("NODE" + str(node) + "_USER"),
            sudo_mode="auto",
        )
        func = ssh_cmd.pssh_cmd

    if _dnf_makecache_once(func, conn=conn, node=node) != 0:
        return 1, "dnf makecache --refresh failed"

    result = func(conn=conn, cmd="dnf --assumeno install " + pkgs)[1]

    # === 新增逻辑1：处理软件包不存在，导致安装失败的问题 ===
    # 先于 “already installed” 判定：多包参数里部分包缺失时，dnf 输出同时含
    # "No match for argument" 与 "Package ... is already installed." / "Nothing to do."，
    # 若先判已安装会把缺失的包静默吞掉。
    if is_missing_package(result):
        mugen_log.logging("error", "pkgs:(%s) does not exist. Installation failed exit script." % pkgs)
        return 1, "package not exists"

    if "is already installed" in result and "Nothing to do" in result:
        mugen_log.logging("info", "pkgs:(%s) is already installed" % pkgs)
        return 0, None

    # === 新增逻辑2：处理软件包安装冲突问题 ===
    if "conflicts" in result and "cannot install the best candidate for the job" in result or "冲突" in result and "无法为该任务安装最佳候选" in result:
        mugen_log.logging("error", "pkgs:(%s) installation conflict. Exiting script." % pkgs)
        return 1, "package installation conflict"

    # 被“升级/替换”的包：绝对不能进入删除清单。
    # 注意 `xargs` 在空输入时退码恒为 0，不能当管道失败哨兵用，
    # 因此这里只取其输出内容，失败与否以 python 侧解析结果为准。
    upCode, upList = func(
        conn=conn,
        cmd="dnf --assumeno install " + pkgs + " 2>&1 | " + AWK_UPGRADING,
    )
    upList = " ".join(upList.split())
    if upCode != 0:
        mugen_log.logging(
            "warn",
            "cannot enumerate packages upgraded by (%s), assume none: rc=%s"
            % (pkgs, upCode),
        )

    up_alt = "|".join(upList.split())

    # 删除清单只允许包含本次真正“新增”的包（Installing* 段），
    # 并与 Upgrading 段做二次求差，杜绝把系统既有包写进清单。
    depCmd = "dnf --assumeno install " + pkgs + " 2>&1 | " + AWK_NEW_PKGS
    if up_alt:
        # grep 的 1 只表示“没有输出行”（依赖全是被升级包），不是失败
        depCmd += " | grep -vxE '" + up_alt + "' || true"
    depCode, depList = func(conn=conn, cmd=depCmd)
    if depCode != 0:
        mugen_log.logging(
            "warn",
            "cannot enumerate dependencies of (%s), keep removal list empty: rc=%s"
            % (pkgs, depCode),
        )
        depList = ""

    attempts = DNF_RETRY_ATTEMPTS
    install_cmd = "dnf --setopt=retries=3 --setopt=timeout=60 -y install " + pkgs
    for attempt in range(1, attempts + 1):
        exitcode, result = func(conn=conn, cmd=install_cmd)
        if exitcode == 0:
            if attempt == 1:
                mugen_log.logging("info", "dnf install ok on first attempt")
            break
        if attempt == 1 and is_stale_metadata_failure(result):
            failed_url = stale_metadata_failed_url(result)
            if failed_url:
                mugen_log.logging("info", "failed_url=%s" % failed_url)
            # sentinel 只保证本机刷新过，不能保证刷新后的元数据没过期
            # （仓库重建后旧 release 仍会 404），这里强制再刷新一次。
            if _dnf_makecache_once(func, conn=conn, node=node, force=True) != 0:
                mugen_log.logging(
                    "error", "dnf metadata refresh failed, not retrying install"
                )
                break
            exitcode, result = func(conn=conn, cmd=install_cmd)
            if exitcode == 0:
                mugen_log.logging(
                    "info",
                    "dnf install succeeded after metadata refresh and retry",
                )
            else:
                mugen_log.logging("error", "refreshed and retried, still failing")
                mugen_log.logging(
                    "warn",
                    "metadata still stale after refresh: repo repodata lags behind files; classified as environment, not a script bug",
                )
            break
        if is_missing_package(result) or is_dnf_conflict(result):
            break
        if is_transient_dnf_failure(result) and attempt < attempts:
            mugen_log.logging(
                "warn",
                "dnf install %s failed on attempt %d/%d, retrying: %s"
                % (
                    pkgs,
                    attempt,
                    attempts,
                    " ".join(str(result or "").split())[:300],
                ),
            )
            time.sleep(5 * attempt)
            continue
        break

    if exitcode != 0:
        log_dnf_failure(pkgs, exitcode, result)

    if exitcode != 0 and is_missing_package(result):
        mugen_log.logging("error", "pkgs:(%s) does not exist. Installation failed exit script." % pkgs)
        return 1, "package not exists"
    if exitcode != 0 and is_dnf_conflict(result):
        mugen_log.logging("error", "pkgs:(%s) installation conflict. Exiting script." % pkgs)
        return 1, "package installation conflict"

    if tmpfile == "":
        tmpfile = tempfile.mkstemp(dir="/tmp")[1]

    # 只写非空包名，避免把空行/空白当成包名传给后续 dnf remove
    with open(tmpfile, "a+") as f:
        for depPkg in depList.split():
            if depPkg and not depPkg.startswith("-"):
                f.write(depPkg + " ")

    if exitcode == 0:
        result = f.name

    return exitcode, result


def rpm_remove(node=1, pkgs="", tmpfile=""):
    """卸载软件包

    Args:
        node (int, optional): 节点号. Defaults to 1.
        pkgs (str, optional): 需要卸载的软件包. Defaults to "".
        tmpfile (str, optional): 安装时所有涉及的包. Defaults to "".

    Returns:
        list: 错误码，卸载列表或错误信息
    """
    if pkgs == "" and tmpfile == "":
        mugen_log.logging(
            "error", "Packages or package files these need to be removed must be added"
        )
        sys.exit(1)

    localtion = os.environ.get("NODE" + str(node) + "_LOCALTION")
    if localtion == "local":
        conn = None

        def func(conn=None, cmd=""):
            local_sudo_pwd = None
            if hasattr(os, "geteuid") and os.geteuid() != 0:
                local_sudo_pwd = os.environ.get("NODE" + str(node) + "_PASSWORD")
            return local_cmd(cmd, conn=conn, sudo_password=local_sudo_pwd)
    else:
        conn = ssh_cmd.pssh_conn(
            os.environ.get("NODE" + str(node) + "_IPV4"),
            os.environ.get("NODE" + str(node) + "_PASSWORD"),
            os.environ.get("NODE" + str(node) + "_SSH_PORT"),
            os.environ.get("NODE" + str(node) + "_USER"),
            sudo_mode="auto",
        )
        func = ssh_cmd.pssh_cmd

    depList = ""
    if tmpfile != "":
        with open(tmpfile, "r") as f:
            depList = f.read()

    remove_list = sanitize_remove_list((pkgs + " " + depList).split())
    if not remove_list:
        mugen_log.logging("info", "nothing to remove after sanitizing, skip dnf remove.")
        if localtion != "local":
            ssh_cmd.pssh_close(conn)
        return 0

    # 关键：禁用 clean_requirements_on_remove（dnf 默认 True）。
    #
    # 实测（openRuyi riscv64 真实仓库）：
    #   dnf install device-mapper  -> util-linux 作为纯依赖被装上，/usr/bin/script 存在
    #   dnf remove  device-mapper  -> clean_requirements_on_remove=True 时级联
    #                                 "Erasing: util-linux"，/usr/bin/script 消失
    #   同样操作在 clean_requirements_on_remove=False 时 util-linux 保留完好
    #
    # 用例 post_test 走 DNF_REMOVE 时会传入本次安装拉进来的全部依赖（如 lvm2、
    # xfsprogs 携带 device-mapper*），once util-linux 被当作"多余依赖"清掉，
    # 运行器下一步 `script -q -c "bash mugen.sh ..."` 就变成
    # "script: command not found"（rc=127），该套件后续所有用例全部 blocked。
    #
    # 用例只应卸载自己显式安装的包；系统和基础包绝不能被隐式级联删除。
    exitcode = func(
        conn=conn,
        cmd="dnf --setopt=clean_requirements_on_remove=False -y remove "
        + " ".join(remove_list),
    )[0]
    if localtion != "local":
        ssh_cmd.pssh_close(conn)
    return exitcode


if __name__ == "__main__":

    parser = argparse.ArgumentParser(
        usage="rpm_manage.py install|remove [-h] [--node NODE] [--pkgs PKG] [--tempfile TEPMFILE]",
        description="manual to this script",
    )
    parser.add_argument(
        "operation", type=str, choices=["install", "remove"], default=None
    )
    parser.add_argument("--node", type=int, default=1)
    parser.add_argument("--pkgs", type=str, default="")
    parser.add_argument("--tempfile", type=str, default="")
    args = parser.parse_args()

    if sys.argv[1] == "install":
        exitcode, output = rpm_install(args.pkgs, args.node, args.tempfile)
        if output == "package not exists":
            # 缺包 -> skipped；由 DNF_INSTALL 读取 255 后退出，避免用信号
            # 终止父 shell 导致退出码/清理流程不确定。
            sys.exit(255)
        if output == "package installation conflict":
            # 包存在但安装冲突 -> failed，不能占用 skipped 的 255。
            sys.exit(247)
        # 仅成功时向 stdout 输出临时文件路径；失败信息走 stderr（mugen_log），
        # 避免 DNF_INSTALL 把错误文本当 tmpfile 捕获、后续 DNF_REMOVE 用它 open() 崩溃
        if exitcode == 0 and output is not None:
            print(output)
        sys.exit(exitcode)
    elif sys.argv[1] == "remove":
        exitcode = rpm_remove(args.node, args.pkgs, args.tempfile)
        sys.exit(exitcode)
    else:
        mugen_log.logging(
            "error",
            "usage: rpm_manage.py install|remove [-h] [--node NODE] [--pkg PKG] [--tempfile TEPMFILE]",
        )
        sys.exit(1)
