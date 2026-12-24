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
# @Desc   : 取证：装 gcc/gcc-c++ 能否解决 clang 的链接失败与
#           `posix_spawn failed: No such file or directory`
# #############################################
#
# 背景：issue #6 的评论 7900599645 称，装 gcc/gcc-c++ 借助 gcc16 引入 binutils 即可解决
# posix_spawn 那条报错。判定只看四件事，不做根因分析：
#
#   rc1  clang -o h h.c                      只装 clang binutils glibc-devel（照 issue 复现前置）
#   rc2a clang -ftime-report h.c             评论针对的那条命令原文（不带 -c，会走链接）
#   rc2b clang -ftime-report -c -o h.o h.c   只编译不链接，把两种失败分开
#   step1末 rpm -q binutils                  装 gcc 之前 binutils 在不在
#
#   装 gcc gcc-c++ 之后同样三条各跑一次（rc3 / rc4a / rc4b）。判读：
#     binutils 装 gcc 前已在 且 后三条全 0        → 办法有效、机制说法不成立（不是靠 binutils）
#     binutils 装 gcc 前已在 且 后三条有非 0      → 评论不成立
#     binutils 装 gcc 前不在 且 Transaction 带入  → 评论成立
#
# 输出契约：每行 `DIAGCLANG key=value`；取不到的读数一律落
# `DIAGCLANG key=UNAVAILABLE reason=...`（empty-value / path-not-found /
# command-not-found / no-output），不静默跳过。
# 只做装包与编译，不改系统配置；post_test 只删本用例产生的临时文件。
# 刻意不 source common_lib.sh：它在 source 时会执行 python3 --version 并可能触发
# dnf install（缺 expect 时），会把非 DIAGCLANG 行混进输出。

EXECUTE_T=40m

DIAG_TMP=/tmp/diagclang

# common_lib 提供 main/LOG_*；本探针刻意不 source 它（避免 python3 --version 污染输出），
# 故就地补最小实现。LOG_* 走 stderr，stdout 只留 DIAGCLANG 行。
function LOG_INFO() { printf '[probe] %s\n' "$*" >&2; }
function LOG_WARN() { printf '[probe][warn] %s\n' "$*" >&2; }

# 已发出的 DIAGCLANG 行数。用全局计数器而不是命令替换，避免把输出吞进子 shell。
__DIAG_N=0

function dg() {
    local key=$1
    local val=$2
    local clean
    if [ -z "${val}" ]; then
        dgu "${key}" empty-value
        return 0
    fi
    clean=$(printf '%s' "${val}" | tr '\r\n\t' ';;;' | tr -s ';' | cut -c1-800)
    printf 'DIAGCLANG %s=%s\n' "${key}" "${clean}"
    __DIAG_N=$((__DIAG_N + 1))
}

function dgu() {
    printf 'DIAGCLANG %s=UNAVAILABLE reason=%s\n' "$1" "$2"
    __DIAG_N=$((__DIAG_N + 1))
}

# 命令返回码：127（命令不存在）不算读数，转成 command-not-found。
function dg_rc() {
    local key=$1
    local rc=$2
    if [ "${rc}" = "127" ]; then
        dgu "${key}" command-not-found
    else
        dg "${key}" "${rc}"
    fi
}

# stderr 头部：文件不存在 → path-not-found；文件为空 → no-output。
function dg_err_head() {
    local key=$1
    local f=$2
    local text
    if [ ! -e "${f}" ]; then
        dgu "${key}" path-not-found
        return 0
    fi
    if [ ! -s "${f}" ]; then
        dgu "${key}" no-output
        return 0
    fi
    text=$(head -n 3 "${f}" | tr '\n' '|' | cut -c1-600)
    dg "${key}" "${text}"
}

function has_posix_spawn() {
    if grep -q 'posix_spawn' "$1" 2>/dev/null; then
        echo "yes"
    else
        echo "no"
    fi
}

# rpm -q：rpm 不存在 → command-not-found；无输出 → no-output。
function dg_rpm() {
    local key=$1
    local pkg=$2
    local out
    if ! command -v rpm > /dev/null 2>&1; then
        dgu "${key}" command-not-found
        return 0
    fi
    out=$(rpm -q "${pkg}" 2>&1 | head -n1)
    if [ -z "${out}" ]; then
        dgu "${key}" no-output
        return 0
    fi
    dg "${key}" "${out}"
}

function pre_test() {
    LOG_INFO "Start of environmental preparation."
    mkdir -p "${DIAG_TMP}"
    LOG_INFO "End of environmental preparation!"
}

function run_test() {
    LOG_INFO "Start of diagnostics."

    dg "host.kernel" "$(uname -r)"
    dg "host.arch" "$(uname -m)"
    dg "host.os_release" "$(grep -E '^(NAME|VERSION_ID|PRETTY_NAME)=' /etc/os-release 2>/dev/null | tr '\n' ' ')"

    # ---- 第 0 步：装任何东西之前的基线 ----
    dg_rpm "step0.rpm_clang" clang
    dg_rpm "step0.rpm_clang23" clang23
    dg_rpm "step0.rpm_gcc" gcc
    dg_rpm "step0.rpm_gcc16" gcc16
    dg_rpm "step0.rpm_binutils" binutils
    dg_rpm "step0.rpm_glibc_devel" glibc-devel
    dg_rpm "step0.rpm_libgcc_s" libgcc-s
    if [ -e /usr/riscv64-openruyi-linux/bin/ld ]; then
        dg "step0.ld_path" "$(ls -l /usr/riscv64-openruyi-linux/bin/ld 2>&1 | head -n1)"
    else
        dgu "step0.ld_path" path-not-found
    fi
    local crt
    crt=$(ls /usr/lib/gcc/riscv64-openruyi-linux/*/crtbeginS.o 2>/dev/null | head -n2 | tr '\n' ' ')
    if [ -z "${crt}" ]; then
        dgu "step0.crtbeginS" path-not-found
    else
        dg "step0.crtbeginS" "${crt}"
    fi

    # ---- 第 1 步：照 issue 复现前置装包，再跑三条命令 ----
    dnf install -y clang binutils glibc-devel > "${DIAG_TMP}/install1.log" 2>&1
    dg_rc "step1.install_rc" "$?"
    dg "step1.installed_clang" "$(grep -cE '^Installing:.*(clang|binutils|glibc-devel)' "${DIAG_TMP}/install1.log" 2>/dev/null)"
    dg_rpm "step1.rpm_binutils" binutils
    dg_rpm "step1.rpm_gcc16" gcc16

    printf 'int main(void){return 0;}\n' > /tmp/diagclang_h.c

    clang -o /tmp/diagclang_h /tmp/diagclang_h.c > "${DIAG_TMP}/e1.out" 2> "${DIAG_TMP}/e1.err"
    dg_rc "step1.link_rc" "$?"
    dg_err_head "step1.link_err_head" "${DIAG_TMP}/e1.err"

    clang -ftime-report /tmp/diagclang_h.c > "${DIAG_TMP}/e2a.out" 2> "${DIAG_TMP}/e2a.err"
    dg_rc "step1.ftime_link_rc" "$?"
    dg_err_head "step1.ftime_link_err_head" "${DIAG_TMP}/e2a.err"
    dg "step1.posix_spawn" "$(has_posix_spawn "${DIAG_TMP}/e2a.err")"

    clang -ftime-report -c -o /tmp/diagclang_h.o /tmp/diagclang_h.c > "${DIAG_TMP}/e2b.out" 2> "${DIAG_TMP}/e2b.err"
    dg_rc "step1.ftime_compileonly_rc" "$?"
    dg_err_head "step1.ftime_compileonly_err_head" "${DIAG_TMP}/e2b.err"
    dg "step1.compileonly_posix_spawn" "$(has_posix_spawn "${DIAG_TMP}/e2b.err")"

    # ---- 第 2 步：装 gcc/gcc-c++，同样三条再来一次 ----
    dnf install -y gcc gcc-c++ > "${DIAG_TMP}/install2.log" 2>&1
    dg_rc "step2.install_rc" "$?"
    dg "step2.installed_pkgs" "$(grep -E '^Installing:' "${DIAG_TMP}/install2.log" 2>/dev/null | awk '{print $2}' | head -n 12 | tr '\n' ' ')"
    dg_rpm "step2.rpm_gcc" gcc
    dg_rpm "step2.rpm_gcc16" gcc16
    dg_rpm "step2.rpm_gcc_cpp" gcc-c++
    dg_rpm "step2.rpm_binutils" binutils
    dg_rpm "step2.rpm_libgcc_s" libgcc-s
    local crt2
    crt2=$(ls /usr/lib/gcc/riscv64-openruyi-linux/*/crtbeginS.o 2>/dev/null | head -n2 | tr '\n' ' ')
    if [ -z "${crt2}" ]; then
        dgu "step2.crtbeginS" path-not-found
    else
        dg "step2.crtbeginS" "${crt2}"
    fi

    clang -o /tmp/diagclang_h /tmp/diagclang_h.c > "${DIAG_TMP}/e3.out" 2> "${DIAG_TMP}/e3.err"
    dg_rc "step2.link_rc" "$?"
    dg_err_head "step2.link_err_head" "${DIAG_TMP}/e3.err"

    clang -ftime-report /tmp/diagclang_h.c > "${DIAG_TMP}/e4a.out" 2> "${DIAG_TMP}/e4a.err"
    dg_rc "step2.ftime_link_rc" "$?"
    dg_err_head "step2.ftime_link_err_head" "${DIAG_TMP}/e4a.err"
    dg "step2.posix_spawn" "$(has_posix_spawn "${DIAG_TMP}/e4a.err")"

    clang -ftime-report -c -o /tmp/diagclang_h.o /tmp/diagclang_h.c > "${DIAG_TMP}/e4b.out" 2> "${DIAG_TMP}/e4b.err"
    dg_rc "step2.ftime_compileonly_rc" "$?"
    dg_err_head "step2.ftime_compileonly_err_head" "${DIAG_TMP}/e4b.err"
    dg "step2.compileonly_posix_spawn" "$(has_posix_spawn "${DIAG_TMP}/e4b.err")"

    # ---- 第 3 步：gcc16 是否声明 binutils（只查不删）----
    local req
    req=$(dnf repoquery --requires gcc16 2>/dev/null | grep -i '^binutils' | head -n2 | tr '\n' ' ')
    if [ -z "${req}" ]; then
        dgu "step3.gcc16_requires_binutils" no-output
    else
        dg "step3.gcc16_requires_binutils" "${req}"
    fi
    local which_gcc which_ld
    which_gcc=$(command -v gcc 2>/dev/null)
    if [ -z "${which_gcc}" ]; then
        dgu "step3.which_gcc" command-not-found
    else
        dg "step3.which_gcc" "${which_gcc}"
    fi
    which_ld=$(command -v ld 2>/dev/null)
    if [ -z "${which_ld}" ]; then
        dgu "step3.which_ld" command-not-found
    else
        dg "step3.which_ld" "${which_ld}"
    fi

    LOG_INFO "Finish of diagnostics."
}

function post_test() {
    LOG_INFO "Start environment cleanup."
    rm -rf /tmp/diagclang_h /tmp/diagclang_h.c /tmp/diagclang_h.o
    LOG_INFO "Finish environment cleanup!"
}

# 没跑起来（一行诊断都没有）判红；跑了但部分项取不到 = 绿 + UNAVAILABLE 行。
function main() {
    local rc=0
    pre_test
    run_test
    if [ "${__DIAG_N}" -eq 0 ]; then
        rc=1
        printf 'DIAGCLANG emitted=0 note=no-diagnostics-ran\n'
    else
        printf 'DIAGCLANG emitted=%d\n' "${__DIAG_N}"
    fi
    post_test
    exit "${rc}"
}

main "$@"
