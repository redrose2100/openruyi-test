#!/usr/bin/bash

# Copyright (c) 2026 openRuyi test team. ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
# You may obtain a copy of Mulan PSL v2 at:
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.

# #############################################
# @Desc   : diag218v8 —— 三条 systemd socket/service 问题的机器读数探针。
#           被测对象（每条一组同样的键）：
#             1 systemd-journal-remote.service
#             2 systemd-networkd.socket
#             3 systemd-journald-audit.socket
#           每组键：unitfile / restart / is-active / is-failed / status /
#           journal / listeners / after5s。
#           全局键：PKG.systemd / PKG.units / SECCOMP.systemd / AUDIT.cmdline。
# #############################################
#
# 输出契约：每一行 `DIAG218V8 <key> <value>`，多行值用 `;` 压成一行，整块原文
# 另以 `[diag218v8 ... raw]` 前缀打到 stderr（日志），保留真实命令行与 rc。
# 取不到的读数一律落 `DIAG218V8 <key> UNAVAILABLE reason=<path-not-found|
# command-not-found|no-output|empty-value>`，后面可带 `rc=`/`first=` 证据，不静默跳过。
#
# 只读边界：本套只有一条状态动作——`systemctl restart <obj>`（这三条本身就是
# 被测对象，restart 是取其行为）。不装包（无 DNF_INSTALL）、不写 /etc、不
# systemctl enable/disable、不 rm、不建临时目录；post_test 因而没有要删的东西。
# 判红只看“一行读数都没发出”：取不到读数 != 用例失败，探针恒 exit 0（唯一例外见下）。
#
# 刻意不 source libs/locallibs/common_lib.sh：
#   1) 它在 source 时会执行 `python3 --version`，把非 DIAG218V8 行混进标准输出；
#   2) 它的 main() 在缺 expect 时会 dnf install，与只读边界冲突。
# 因此 LOG_* 在此就地补最小实现（走 stderr），并自己定义 main()。
#
# 判定：`CASE_RESULT 0 emitted=<N>`，N 是本次真正发出的 DIAG218V8 行数。
# N == 0 时打印 `emitted=0 note=no-diagnostics-ran` 并 exit 1——一行诊断都没跑到
# 不能静默通过（clangprobe 踩过：seccomp 之外全空，套件却一直是“绿”）。
#
# 两处口径说明（避免读数被误读）：
#   - `<obj>.unitfile`：rc=0 落 `rc=0 first=<首行>`；rc!=0（unit 不存在回
#     `No files found for ...`，或探针侧没有 systemctl 回 127）按约定落
#     `UNAVAILABLE reason=command-not-found rc=<n> first=<首行>`，原文仍进 raw 块。
#   - `<obj>.is-active` 与 `<obj>.is-failed` 各占一行（`systemctl is-active` /
#     `systemctl is-failed` 是两条独立读数，rc 非 0 是读数本身而不是取不到）。
#   - `<obj>.listeners` 的 `matches=0` 同样是读数（networkd.socket 走 netlink，
#     `ss -lntup` 只列 TCP/UDP，本来就不该有匹配），只有探针侧缺 ss 才 UNAVAILABLE。
#   - 单条读数超过上限时截断并在尾部标 `[truncated]`，原文仍在 raw 块里。

EXECUTE_T=45m

# 单条读数长度上限：status 25 行 / journal 30 行按字符数截断，不按行丢。
DIAGV8_MAX=3000

# 已发出的 DIAG218V8 行数。用全局计数器而不是命令替换，避免把输出吞进子 shell。
__DIAG_N=0
__DIAG_RAW=""
__DIAG_GROUP=""
DG_OUT=""
DG_RC=0

# common_lib 提供 LOG_*；本探针不 source 它，故就地补最小实现，全部走 stderr。
function LOG_INFO() { printf '[probe] %s\n' "$*" >&2; }
function LOG_WARN() { printf '[probe][warn] %s\n' "$*" >&2; }
function LOG_ERROR() { printf '[probe][error] %s\n' "$*" >&2; }

# 读数清洗链只此一处：换行/制表压成分号、连续分号合并、按上限截断。
function diag_clean() {
    local val=$1
    local max=$2
    local clean
    clean=$(printf '%s' "${val}" | tr '\r\n\t' ';;;' | tr -s ';' | cut -c1-"${max}")
    clean=${clean#;}
    clean=${clean%;}
    printf '%s' "${clean}"
}

# 一条读数一行；空值落 UNAVAILABLE reason=empty-value，不悄悄的什么都不打。
function diag_emit_max() {
    local key=$1
    local val=$2
    local max=$3
    local clean
    clean=$(diag_clean "${val}" "${max}")
    if [ -z "${clean}" ]; then
        diag_unavail "${key}" empty-value
        return 0
    fi
    if [ "${#clean}" -ge "${max}" ]; then
        clean="${clean} [truncated]"
    fi
    printf 'DIAG218V8 %s %s\n' "${key}" "${clean}"
    __DIAG_N=$((__DIAG_N + 1))
}

function diag_emit() {
    diag_emit_max "$1" "$2" "${DIAGV8_MAX}"
}

# 取不到：reason 只允许 path-not-found / command-not-found / no-output / empty-value，
# 其余证据（rc=/first=）跟在 reason 后面，方便 grep 归类又不丢现场。
function diag_unavail() {
    local key=$1
    local reason=$2
    local extra=$3
    if [ -n "${extra}" ]; then
        printf 'DIAG218V8 %s UNAVAILABLE reason=%s %s\n' "${key}" "${reason}" "${extra}"
    else
        printf 'DIAG218V8 %s UNAVAILABLE reason=%s\n' "${key}" "${reason}"
    fi
    __DIAG_N=$((__DIAG_N + 1))
}

# 跑一段 shell（允许管道/命令替换），结果放 DG_OUT / DG_RC，原文同时进 raw 缓冲。
function diag_run() {
    DG_OUT=$(bash -c "$1" 2>&1)
    DG_RC=$?
    printf -v __DIAG_RAW '%s\n[diag218v8 %s raw] %s rc=%s\n%s' \
        "${__DIAG_RAW}" "${__DIAG_GROUP}" "$1" "${DG_RC}" "${DG_OUT}"
}

# 同 diag_run，但原文只记 rc 与行数（`rpm -ql systemd` 这类上千行的清单会把
# 日志淹掉），键行仍由调用方按需取前若干条命中。
function diag_run_count_only() {
    DG_OUT=$(bash -c "$1" 2>&1)
    DG_RC=$?
    printf -v __DIAG_RAW '%s\n[diag218v8 %s raw] %s rc=%s lines=%s (list omitted)\n' \
        "${__DIAG_RAW}" "${__DIAG_GROUP}" "$1" "${DG_RC}" \
        "$(diag_count_lines "${DG_OUT}")"
}

# 整块原文进日志，带组号与真实命令行、rc。
function diag_raw_flush() {
    LOG_INFO "${__DIAG_RAW}"
    __DIAG_RAW=""
}

# 非空行计数：空输入落 0（grep -c 对空输入回 0 但 rc=1，这里只取数字）。
function diag_count_lines() {
    local n
    n=$(printf '%s\n' "$1" | grep -c .)
    [ -n "${n}" ] || n=0
    printf '%s' "${n}"
}

# 首行：给 unitfile / 失败现场留证据。
function diag_first_line() {
    printf '%s\n' "$1" | head -n 1
}

# 一个被测对象取完 8 个键。obj 是 unit 全名，kw 是 ss 侧的关键字：
#   journal-remote: 19596 / networkd: /run/systemd/netif / journald-audit: audit
function diag_object() {
    local obj=$1
    local kw=$2
    local first=""
    local lines=""
    local n=0

    # 1) unitfile：rc + 首行。unit 不存在与“探针侧没有 systemctl”都按
    #    约定落 command-not-found，rc/first 跟在 reason 后面保留现场。
    if command -v systemctl >/dev/null 2>&1; then
        diag_run "systemctl cat ${obj} 2>&1"
        first=$(diag_first_line "${DG_OUT}")
        if [ "${DG_RC}" -eq 0 ] && [ -n "${DG_OUT}" ]; then
            diag_emit "${obj}.unitfile" "rc=0 first=${first}"
        elif [ -z "${DG_OUT}" ]; then
            diag_unavail "${obj}.unitfile" no-output "rc=${DG_RC}"
        else
            diag_unavail "${obj}.unitfile" command-not-found "rc=${DG_RC} first=${first}"
        fi
    else
        diag_unavail "${obj}.unitfile" command-not-found
    fi

    # 2) restart：唯一的状态动作。原文连 `rc=<n>` 一起落读数。
    if command -v systemctl >/dev/null 2>&1; then
        diag_run "systemctl restart ${obj} 2>&1; echo rc=\$?"
        diag_emit "${obj}.restart" "${DG_OUT}"
    else
        diag_unavail "${obj}.restart" command-not-found
    fi

    # 3) is-active：rc 非 0（inactive/failed/unknown）是读数本身，不算取不到。
    if command -v systemctl >/dev/null 2>&1; then
        diag_run "systemctl is-active ${obj} 2>&1"
        if [ -n "${DG_OUT}" ]; then
            diag_emit "${obj}.is-active" "is-active=${DG_OUT} rc=${DG_RC}"
        else
            diag_unavail "${obj}.is-active" no-output "rc=${DG_RC}"
        fi
    else
        diag_unavail "${obj}.is-active" command-not-found
    fi

    # 4) is-failed：与 is-active 成对，各一行。
    if command -v systemctl >/dev/null 2>&1; then
        diag_run "systemctl is-failed ${obj} 2>&1"
        if [ -n "${DG_OUT}" ]; then
            diag_emit "${obj}.is-failed" "is-failed=${DG_OUT} rc=${DG_RC}"
        else
            diag_unavail "${obj}.is-failed" no-output "rc=${DG_RC}"
        fi
    else
        diag_unavail "${obj}.is-failed" command-not-found
    fi

    # 5) status：前 25 行（含 Loaded/Active/Main PID）。
    if command -v systemctl >/dev/null 2>&1; then
        diag_run "systemctl status --no-pager -l ${obj} 2>&1"
        if [ -n "${DG_OUT}" ]; then
            lines=$(printf '%s\n' "${DG_OUT}" | head -n 25)
            n=$(diag_count_lines "${lines}")
            diag_emit "${obj}.status" \
                "rc=${DG_RC} lines=${n}/$(diag_count_lines "${DG_OUT}") ${lines}"
        else
            diag_unavail "${obj}.status" no-output "rc=${DG_RC}"
        fi
    else
        diag_unavail "${obj}.status" command-not-found
    fi

    # 6) journal：restart 之后取 -n 30 原文；空日志是读数，但按契约记 no-output
    #    并带 rc，避免和“探针没跑”混淆。
    if command -v journalctl >/dev/null 2>&1; then
        diag_run "journalctl -u ${obj} --no-pager -n 30 2>&1"
        if [ -n "${DG_OUT}" ]; then
            diag_emit "${obj}.journal" \
                "rc=${DG_RC} lines=$(diag_count_lines "${DG_OUT}") ${DG_OUT}"
        else
            diag_unavail "${obj}.journal" no-output "rc=${DG_RC}"
        fi
    else
        diag_unavail "${obj}.journal" command-not-found
    fi

    # 7) listeners：ss 侧按关键字过滤。matches=0 是读数（netlink/unix 不在
    #    ss -lntup 视野里），探针侧缺 ss 才 UNAVAILABLE。
    if command -v ss >/dev/null 2>&1; then
        diag_run "ss -lntup 2>/dev/null | grep -i '${kw}'"
        n=$(diag_count_lines "${DG_OUT}")
        if [ "${n}" -eq 0 ]; then
            diag_emit "${obj}.listeners" "matches=0 rc=${DG_RC} keyword=${kw}"
        else
            diag_emit "${obj}.listeners" "matches=${n} rc=${DG_RC} keyword=${kw} ${DG_OUT}"
        fi
    else
        diag_unavail "${obj}.listeners" command-not-found
    fi

    # 8) after5s：restart 后 5 秒再看一次 is-active，与第 3 条对照。
    if command -v systemctl >/dev/null 2>&1; then
        diag_run "sleep 5; systemctl is-active ${obj} 2>&1; echo rc=\$?"
        diag_emit "${obj}.after5s" "${DG_OUT}"
    else
        diag_unavail "${obj}.after5s" command-not-found
    fi

    diag_raw_flush
}

# G1 PKG.*：systemd 包的版本与 unit 文件归属。PKG.units 的 matches=0 是读数
# （三个 unit 都不由 systemd 包提供），只有 rpm 侧取不到才 UNAVAILABLE。
function diag_group_pkg() {
    __DIAG_GROUP=G1

    if ! command -v rpm >/dev/null 2>&1; then
        diag_unavail PKG.systemd command-not-found
        diag_unavail PKG.units command-not-found
        return 0
    fi

    diag_run "rpm -q systemd 2>&1"
    if [ -n "${DG_OUT}" ]; then
        diag_emit PKG.systemd "rc=${DG_RC} ${DG_OUT}"
    else
        diag_unavail PKG.systemd no-output "rc=${DG_RC}"
    fi

    diag_run_count_only "rpm -ql systemd 2>&1"
    if [ "${DG_RC}" -ne 0 ]; then
        diag_unavail PKG.units command-not-found \
            "rc=${DG_RC} first=$(diag_first_line "${DG_OUT}")"
    else
        local hits=""
        local n=0
        # 命中总数按全量算，展示按约定只取前 20 条，避免把总数漏成 20。
        hits=$(printf '%s\n' "${DG_OUT}" | grep -E 'journal-remote|networkd|journald-audit')
        n=$(diag_count_lines "${hits}")
        hits=$(printf '%s\n' "${hits}" | head -n 20)
        diag_emit PKG.units "matches=${n} shown=$(diag_count_lines "${hits}") ${hits}"
    fi

    diag_raw_flush
}

# G2 SECCOMP.* / AUDIT.*：内核侧两个前置读数。
#   seccomp 决定 systemd-journal-remote 起不起得来；audit=0 决定
#   systemd-journald-audit.socket 有没有意义，两者都必须留原文。
function diag_group_kernel() {
    local seccomp=""
    local show=""
    local fail_reason=""
    local fail_src=""

    __DIAG_GROUP=G2

    if [ ! -r /proc/1/status ]; then
        fail_reason="path-not-found"
        fail_src="where=/proc/1/status"
    else
        diag_run "grep -i seccomp /proc/1/status 2>&1"
        if [ -n "${DG_OUT}" ]; then
            # grep rc=1 表示内核没有 Seccomp 字段，这是读数，不是取不到。
            seccomp="seccomp=$(diag_clean "${DG_OUT}" 600) rc=${DG_RC}"
        else
            fail_reason="no-output"
            fail_src="where=/proc/1/status"
        fi
    fi

    if command -v systemctl >/dev/null 2>&1; then
        diag_run "systemctl show systemd-journal-remote -p ExecStart -p Restart -p Type 2>&1"
        if [ -n "${DG_OUT}" ]; then
            show="show=$(diag_clean "${DG_OUT}" 1200) rc=${DG_RC}"
        elif [ -z "${fail_reason}" ]; then
            fail_reason="no-output"
            fail_src="where=systemctl-show"
        fi
    elif [ -z "${fail_reason}" ]; then
        fail_reason="command-not-found"
        fail_src="where=systemctl"
    fi

    if [ -n "${fail_reason}" ]; then
        diag_unavail SECCOMP.systemd "${fail_reason}" "${fail_src}"
    else
        diag_emit SECCOMP.systemd "${seccomp} | ${show}"
    fi

    diag_run "cat /proc/cmdline 2>&1"
    if [ "${DG_RC}" -ne 0 ] || [ ! -r /proc/cmdline ]; then
        diag_unavail AUDIT.cmdline path-not-found "rc=${DG_RC}"
    elif [ -z "${DG_OUT}" ]; then
        diag_unavail AUDIT.cmdline no-output "rc=${DG_RC}"
    else
        # cmdline 里有没有 audit=0 是 journald-audit 的判据，原样落；
        # 整条通常 < 500 字符，超上限时尾部有 [truncated] 标记。
        diag_emit AUDIT.cmdline "${DG_OUT}"
    fi

    diag_raw_flush
}

# G3 三个被测对象：每个 8 条读数，共 24 条。
function diag_group_units() {
    __DIAG_GROUP=G3
    diag_object systemd-journal-remote.service 19596
    diag_object systemd-networkd.socket /run/systemd/netif
    diag_object systemd-journald-audit.socket audit
}

function pre_test() {
    LOG_INFO "Start diag218v8 pre-check (read-only, systemctl restart only)."
    if ! command -v systemctl >/dev/null 2>&1; then
        LOG_WARN "systemctl not found on this host; every systemctl key will be UNAVAILABLE."
    fi
    return 0
}

function run_test() {
    LOG_INFO "Start diag218v8 collection."
    diag_group_pkg
    diag_group_kernel
    diag_group_units
    LOG_INFO "Finish diag218v8 collection."
    return 0
}

function post_test() {
    LOG_INFO "start environment cleanup."
    # 本套不建临时目录、不装包、不写文件、不 enable 服务；restart 已在 run_test 内
    # 完成，没有要做或能做的还原动作，这里只留轨迹。
    LOG_INFO "diag218v8 is read-only beyond systemctl restart, nothing to remove."
    LOG_INFO "Finish environment cleanup!"
}

# 判定只看“有没有发出读数”：N>0 一律 CASE_RESULT 0；N==0 判红 exit 1，
# 不许一行诊断都没跑到还静默通过。
function main() {
    local rc=0
    pre_test
    run_test
    if [ "${__DIAG_N}" -eq 0 ]; then
        printf 'CASE_RESULT 1 emitted=0 note=no-diagnostics-ran\n'
        rc=1
    else
        printf 'CASE_RESULT 0 emitted=%d\n' "${__DIAG_N}"
    fi
    post_test
    LOG_INFO "DIAG218V8 emitted=${__DIAG_N} rc=${rc}"
    exit "${rc}"
}

main "$@"
