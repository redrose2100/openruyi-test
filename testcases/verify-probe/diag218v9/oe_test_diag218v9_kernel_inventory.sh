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
# @Desc   : diag218v9 —— 内核镜像清单与更新可用性的只读机器读数探针。
#           用途：判两条 kernel 用例的跳过判据是否可信。它们读
#           `/boot/vmlinuz-*`，实测计数为 0，而管道吞掉了 ls 的 rc，导致
#           “没有内核镜像”与“探针写错”无法区分。
#           取 17 个键：BOOT.* / MODULES.* / PKG.* / RUN.* / UPD.*。
# #############################################
#
# 输出契约：每一行 `DIAG218V9 <key> <value>`，多行值用 `;` 压成一行，整块原文
# 另以 `[diag218v9 raw]` 前缀打到 stderr，保留真实命令行与 rc。
# 取不到的读数一律落 `DIAG218V9 <key> UNAVAILABLE reason=<path-not-found|
# command-not-found|no-output|empty-value>`，后面可带 `where=`/`rc=`/`secs=` 证据。
#
# 只有 DIAG218V9 / CASE_RESULT 两种行允许进标准输出；LOG_* 与原文块全部走 stderr。
#
# 只读边界：不装包（无 DNF_INSTALL）、不写 /etc、不 systemctl 启停、不 rm、
# 不 reboot、不建临时文件。dnf 一律只走 check-update / repoquery / repolist。
# 判红只看“一行读数都没发出”：取不到读数 != 用例失败，探针恒 exit 0（唯一例外见下）。
#
# 刻意不 source libs/locallibs/common_lib.sh：
#   1) 它在 source 时会执行 `python3 --version`，把非 DIAG218V9 行混进标准输出；
#   2) 它的 main() 在缺 expect 时会 dnf install，与只读边界冲突。
# 因此 LOG_* 在此就地补最小实现（走 stderr），并自己定义 main()。
#
# 判定：`CASE_RESULT 0 emitted=<N>`，N 是本次真正发出的 DIAG218V9 行数。
# N == 0 时打印 `emitted=0 note=no-diagnostics-ran` 并 exit 1。
#
# 两处口径说明（避免读数被误读）：
#   - `BOOT.vmlinuz` 直接取 ls 的 rc（`2>&1` 后不接管道），这就是被 kernel 用例
#     那条 `ls /boot/vmlinuz-* | grep -c .` 吞掉的信息：同一台机器上
#     ls rc=2 / count=0 同时成立，说明 /boot 下确实没有 vmlinuz-*，不是 grep 写错。
#     `BOOT.count` 同时落 `ls_rc=` 与 `pipe_rc=`，把“计数”和“ls 到底成没成功”分开。
#   - `UPD.repoquery` 按契约给的命令行执行，末尾 `echo rc=$?` 取的是管道最后一段
#     （head）的 rc，不是 dnf 的 rc；该键的值里因此另带 `pipeline=1`，
#     真正的“有没有可更新内核”看 `UPD.check` / `UPD.check_all` 的两条 rc
#     （0 = 无更新，100 = 有更新，其它 = 取不到）。

EXECUTE_T=45m

# 单条读数长度上限（字符数），超限截断并标 [truncated]，原文仍在 raw 块里。
DIAGV9_MAX=3000

# 每键执行超时：常规 120s；dnf 三条 300s。
DIAGV9_T_SHORT=120
DIAGV9_T_DNF=300

# 已发出的 DIAG218V9 行数。用全局计数器而不是命令替换，避免把输出吞进子 shell。
__DIAG_N=0
__DIAG_RAW=""
DG_OUT=""
DG_RC=0
DG_TIMEOUT=0
DG_SECS=0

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

# 取不到：reason 只允许 path-not-found / command-not-found / no-output / empty-value，
# 其余证据（where=/rc=/secs=）跟在 reason 后面，方便 grep 归类又不丢现场。
function diag_unavail() {
    local key=$1
    local reason=$2
    local extra=$3
    if [ -n "${extra}" ]; then
        printf 'DIAG218V9 %s UNAVAILABLE reason=%s %s\n' "${key}" "${reason}" "${extra}"
    else
        printf 'DIAG218V9 %s UNAVAILABLE reason=%s\n' "${key}" "${reason}"
    fi
    __DIAG_N=$((__DIAG_N + 1))
}

# 一条读数一行；清理后为空落 UNAVAILABLE reason=empty-value，不悄悄什么都不打。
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
    printf 'DIAG218V9 %s %s\n' "${key}" "${clean}"
    __DIAG_N=$((__DIAG_N + 1))
}

function diag_emit() {
    diag_emit_max "$1" "$2" "${DIAGV9_MAX}"
}

# 命令输出为空按 no-output 记（带 rc），超时按 no-output 记（带 secs），
# 区分“跑了但空”“没跑”“跑不完”。prefix 用来给管道类读数标 pipeline=1。
function diag_emit_rc() {
    local key=$1
    local val=$2
    local rc=$3
    local prefix=$4
    if [ "${DG_TIMEOUT}" -eq 1 ]; then
        diag_unavail "${key}" no-output "secs=${DG_SECS} note=timeout"
        return 0
    fi
    if [ -z "$(diag_clean "${val}" "${DIAGV9_MAX}")" ]; then
        diag_unavail "${key}" no-output "rc=${rc}"
        return 0
    fi
    if [ -n "${prefix}" ]; then
        diag_emit "${key}" "${prefix} rc=${rc} ${val}"
    else
        diag_emit "${key}" "rc=${rc} ${val}"
    fi
}

# 命令自己已经把 rc 打进输出（`…; echo rc=$?`）的键走这条，不再重复前缀 rc。
function diag_emit_cmd() {
    local key=$1
    local prefix=$2
    if [ "${DG_TIMEOUT}" -eq 1 ]; then
        diag_unavail "${key}" no-output "secs=${DG_SECS} note=timeout"
        return 0
    fi
    if [ -z "$(diag_clean "${DG_OUT}" "${DIAGV9_MAX}")" ]; then
        diag_unavail "${key}" no-output "rc=${DG_RC}"
        return 0
    fi
    if [ -n "${prefix}" ]; then
        diag_emit "${key}" "${prefix} ${DG_OUT}"
    else
        diag_emit "${key}" "${DG_OUT}"
    fi
}

# 跑一段 shell（允许管道/命令替换），带每键超时，结果放 DG_OUT / DG_RC；
# 原文同时进 raw 缓冲。DG_TIMEOUT=1 表示 timeout(1) 打了 124，读数按取不到记。
function diag_run() {
    local secs=$1
    local cmd=$2
    DG_OUT=""
    DG_TIMEOUT=0
    DG_SECS=${secs}
    if command -v timeout >/dev/null 2>&1; then
        DG_OUT=$(timeout "${secs}" bash -c "${cmd}" 2>&1)
        DG_RC=$?
        [ "${DG_RC}" -eq 124 ] && DG_TIMEOUT=1
    else
        DG_OUT=$(bash -c "${cmd}" 2>&1)
        DG_RC=$?
    fi
    printf -v __DIAG_RAW '%s\n[diag218v9 raw] secs=%s %s rc=%s timeout=%s\n%s' \
        "${__DIAG_RAW}" "${secs}" "${cmd}" "${DG_RC}" "${DG_TIMEOUT}" "${DG_OUT}"
}

# 整块原文进日志（stderr），带真实命令行、rc 与超时标记。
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

# 需要某外部命令的键：缺命令落 command-not-found，不再去跑一段注定 127 的读数。
function diag_need_cmd() {
    local key=$1
    local cmd=$2
    if ! command -v "${cmd}" >/dev/null 2>&1; then
        diag_unavail "${key}" command-not-found "where=${cmd}"
        return 1
    fi
    return 0
}

# 需要某路径存在的键：缺路径落 path-not-found，不再去跑一段注定报错的读数。
function diag_need_path() {
    local key=$1
    local path=$2
    if [ ! -e "${path}" ]; then
        diag_unavail "${key}" path-not-found "where=${path}"
        return 1
    fi
    return 0
}

# G1 启动与镜像布局：BOOT.* 共 5 键。
#   BOOT.vmlinuz 的 rc 必须直接取 ls 的 rc——`2>&1` 后不接管道。
#   被 kernel 用例用的 `ls /boot/vmlinuz-* | grep -c .` 只留得下计数，
#   这里把两边的读数并排放，跳过判据才可判。
function diag_group_boot() {
    __DIAG_GROUP=G1

    if diag_need_path BOOT.ls /boot; then
        diag_run "${DIAGV9_T_SHORT}" 'ls -l /boot | head -30'
        diag_emit_rc BOOT.ls "${DG_OUT}" "${DG_RC}" pipeline=1
    fi

    diag_run "${DIAGV9_T_SHORT}" 'ls -1 /boot/vmlinuz-* 2>&1'
    if [ "${DG_TIMEOUT}" -eq 1 ]; then
        diag_unavail BOOT.vmlinuz no-output "secs=${DIAGV9_T_SHORT} note=timeout"
    else
        diag_emit_rc BOOT.vmlinuz "${DG_OUT}" "${DG_RC}"
    fi

    # 计数与 ls 的 rc 分两次取：先按契约跑管道取计数，再单独跑一次 ls 取它自己的 rc。
    local count=""
    local pipe_rc=0
    local ls_rc=0
    count=$(timeout "${DIAGV9_T_SHORT}" bash -c \
        'ls -1 /boot/vmlinuz-* 2>/dev/null | grep -c .' 2>&1)
    pipe_rc=$?
    timeout "${DIAGV9_T_SHORT}" bash -c 'ls -1 /boot/vmlinuz-* >/dev/null 2>&1' 2>&1
    ls_rc=$?
    printf -v __DIAG_RAW '%s\n[diag218v9 raw] BOOT.count count_cmd=ls -1 /boot/vmlinuz-* | grep -c . pipe_rc=%s ls_rc=%s count=%s\n' \
        "${__DIAG_RAW}" "${pipe_rc}" "${ls_rc}" "${count}"
    if [ "${ls_rc}" -eq 124 ] || [ "${pipe_rc}" -eq 124 ]; then
        diag_unavail BOOT.count no-output "secs=${DIAGV9_T_SHORT} note=timeout"
    else
        diag_emit BOOT.count "count=${count} ls_rc=${ls_rc} pipe_rc=${pipe_rc}"
    fi

    diag_run "${DIAGV9_T_SHORT}" \
        'ls -l /boot/extlinux 2>&1 | head -10; cat /boot/extlinux/extlinux.conf 2>&1 | head -20'
    diag_emit_rc BOOT.extlinux "${DG_OUT}" "${DG_RC}" pipeline=1

    diag_run "${DIAGV9_T_SHORT}" \
        'test -f /boot/grub/grub.cfg; echo rc=$?; command -v grub-reboot grub-editenv 2>&1'
    diag_emit_cmd BOOT.grub

    diag_raw_flush
}

# G2 模块目录与内核文件：MODULES.* 共 3 键。
#   openRuyi 的 riscv64 镜像有时只有 image 没有 vmlinuz，
#   两个键并存才能区分“没有内核”与“换了个文件名”。
function diag_group_modules() {
    __DIAG_GROUP=G2

    # 三个键各取各的读数：父目录缺失时 ls 自己会报错，键行照样落一条，
    # 不能让一个 MODULES.dirs 的 path-not-found 把另外两个键整段吞掉。
    diag_run "${DIAGV9_T_SHORT}" 'ls -d /usr/lib/modules/*/ 2>&1'
    diag_emit_rc MODULES.dirs "${DG_OUT}" "${DG_RC}"

    diag_run "${DIAGV9_T_SHORT}" 'ls -l /usr/lib/modules/*/vmlinuz 2>&1 | head -10'
    diag_emit_rc MODULES.vmlinuz "${DG_OUT}" "${DG_RC}" pipeline=1

    diag_run "${DIAGV9_T_SHORT}" 'ls -l /usr/lib/modules/*/image 2>&1 | head -10'
    diag_emit_rc MODULES.image "${DG_OUT}" "${DG_RC}" pipeline=1

    diag_raw_flush
}

# G3 包与运行态：PKG.* 2 键 + RUN.* 3 键。
#   PKG.linux 的 rc 是读数（1 = 没这个包），不是取不到；
#   PKG.linux_all 用 `^linux` 收全部内核相关包名，判“仓库只有一个内核包”的前提。
function diag_group_pkg_runtime() {
    __DIAG_GROUP=G3

    if diag_need_cmd PKG.linux rpm; then
        diag_run "${DIAGV9_T_SHORT}" 'rpm -q linux 2>&1; echo rc=$?'
        diag_emit_cmd PKG.linux
    fi

    if diag_need_cmd PKG.linux_all rpm; then
        diag_run "${DIAGV9_T_SHORT}" \
            "rpm -qa --qf '%{NAME}-%{VERSION}-%{RELEASE}.%{ARCH}\\n' | grep -E '^linux' | sort"
        diag_emit_rc PKG.linux_all "${DG_OUT}" "${DG_RC}"
    fi

    diag_run "${DIAGV9_T_SHORT}" 'uname -r'
    diag_emit_rc RUN.uname "${DG_OUT}" "${DG_RC}"

    if diag_need_path RUN.boot_id /proc/sys/kernel/random/boot_id; then
        diag_run "${DIAGV9_T_SHORT}" 'cat /proc/sys/kernel/random/boot_id'
        diag_emit_rc RUN.boot_id "${DG_OUT}" "${DG_RC}"
    fi

    if diag_need_path RUN.cmdline /proc/cmdline; then
        diag_run "${DIAGV9_T_SHORT}" 'cat /proc/cmdline'
        diag_emit_rc RUN.cmdline "${DG_OUT}" "${DG_RC}"
    fi

    diag_raw_flush
}

# G4 更新可用性：UPD.* 4 键，全部只读，超时放宽到 300s。
#   check-update 的 rc 语义：0 = 没有可更新包，100 = 有可更新包，其它 = 取不到。
#   这三条用来判“仓库只有一个内核包”到底意味着什么：没有更新的内核、
#   还是根本没有可用的 kernel 源。
function diag_group_update() {
    __DIAG_GROUP=G4

    if diag_need_cmd UPD.check dnf; then
        diag_run "${DIAGV9_T_DNF}" 'dnf -q check-update linux; echo rc=$?'
        diag_emit_cmd UPD.check
    fi

    if diag_need_cmd UPD.check_all dnf; then
        diag_run "${DIAGV9_T_DNF}" "dnf -q check-update 'linux*'; echo rc=\$?"
        diag_emit_cmd UPD.check_all
    fi

    if diag_need_cmd UPD.repoquery dnf; then
        # 契约命令行原样执行：末尾 rc 是管道最后一段（head）的，故另标 pipeline=1。
        diag_run "${DIAGV9_T_DNF}" \
            "dnf -q repoquery --available --nevra 'linux*' 2>&1 | sort | head -20; echo rc=\$?"
        diag_emit_cmd UPD.repoquery pipeline=1
    fi

    if diag_need_cmd UPD.repolist dnf; then
        diag_run "${DIAGV9_T_DNF}" 'dnf -q repolist --enabled 2>&1 | head -10'
        diag_emit_rc UPD.repolist "${DG_OUT}" "${DG_RC}" pipeline=1
    fi

    diag_raw_flush
}

function pre_test() {
    LOG_INFO "Start diag218v9 pre-check (read-only, no package operations)."
    if ! command -v dnf >/dev/null 2>&1; then
        LOG_WARN "dnf not found on this host; every UPD.* key will be UNAVAILABLE."
    fi
    return 0
}

function run_test() {
    LOG_INFO "Start diag218v9 collection."
    diag_group_boot
    diag_group_modules
    diag_group_pkg_runtime
    diag_group_update
    LOG_INFO "Finish diag218v9 collection."
    return 0
}

function post_test() {
    LOG_INFO "start environment cleanup."
    # 本套全程只读：不装包、不写文件、不启停服务、不建临时目录，没有要还原的动作。
    LOG_INFO "diag218v9 is read-only, nothing to remove."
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
    LOG_INFO "DIAG218V9 emitted=${__DIAG_N} rc=${rc}"
    exit "${rc}"
}

main "$@"
