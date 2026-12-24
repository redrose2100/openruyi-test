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
# 输出契约：每行 `DIAGCLANG key=value`，取不到写 `UNAVAILABLE reason=...`。
# 只做装包与编译，不改系统配置；post_test 只删本用例产生的临时文件。
# 刻意不 source common_lib.sh：它在 source 时会执行 python3 --version 并可能触发
# dnf install（缺 expect 时），会把非 DIAGCLANG 行混进输出。

EXECUTE_T=40m

DIAG_TMP=/tmp/diagclang

function dg() {
    local key=$1
    local val=$2
    local clean
    clean=$(printf '%s' "${val}" | tr '\r\n\t' ';;;' | tr -s ';' | cut -c1-800)
    echo "DIAGCLANG ${key}=${clean}"
}

function err_head() {
    local f=$1
    if [ -s "$f" ]; then
        head -n 3 "$f" | tr '\n' '|' | cut -c1-600
    else
        echo "EMPTY"
    fi
}

function has_posix_spawn() {
    if grep -q 'posix_spawn' "$1" 2>/dev/null; then
        echo "yes"
    else
        echo "no"
    fi
}

function rpm_line() {
    local out
    out=$(rpm -q "$1" 2>&1 | head -n1)
    if [ -z "$out" ]; then
        out="EMPTY"
    fi
    printf '%s' "$out"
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
    dg "step0.rpm_clang" "$(rpm_line clang)"
    dg "step0.rpm_clang23" "$(rpm_line clang23)"
    dg "step0.rpm_gcc" "$(rpm_line gcc)"
    dg "step0.rpm_gcc16" "$(rpm_line gcc16)"
    dg "step0.rpm_binutils" "$(rpm_line binutils)"
    dg "step0.rpm_glibc_devel" "$(rpm_line glibc-devel)"
    dg "step0.rpm_libgcc_s" "$(rpm_line libgcc-s)"
    if [ -e /usr/riscv64-openruyi-linux/bin/ld ]; then
        dg "step0.ld_path" "$(ls -l /usr/riscv64-openruyi-linux/bin/ld 2>&1 | head -n1)"
    else
        dg "step0.ld_path" "ABSENT"
    fi
    local crt
    crt=$(ls /usr/lib/gcc/riscv64-openruyi-linux/*/crtbeginS.o 2>/dev/null | head -n2 | tr '\n' ' ')
    dg "step0.crtbeginS" "${crt:-ABSENT}"

    # ---- 第 1 步：照 issue 复现前置装包，再跑三条命令 ----
    dnf install -y clang binutils glibc-devel > "${DIAG_TMP}/install1.log" 2>&1
    dg "step1.install_rc" "$?"
    dg "step1.installed_clang" "$(grep -cE '^Installing:.*(clang|binutils|glibc-devel)' "${DIAG_TMP}/install1.log" 2>/dev/null)"
    dg "step1.rpm_binutils" "$(rpm_line binutils)"
    dg "step1.rpm_gcc16" "$(rpm_line gcc16)"

    printf 'int main(void){return 0;}\n' > /tmp/diagclang_h.c

    clang -o /tmp/diagclang_h /tmp/diagclang_h.c > "${DIAG_TMP}/e1.out" 2> "${DIAG_TMP}/e1.err"
    dg "step1.link_rc" "$?"
    dg "step1.link_err_head" "$(err_head "${DIAG_TMP}/e1.err")"

    clang -ftime-report /tmp/diagclang_h.c > "${DIAG_TMP}/e2a.out" 2> "${DIAG_TMP}/e2a.err"
    dg "step1.ftime_link_rc" "$?"
    dg "step1.ftime_link_err_head" "$(err_head "${DIAG_TMP}/e2a.err")"
    dg "step1.posix_spawn" "$(has_posix_spawn "${DIAG_TMP}/e2a.err")"

    clang -ftime-report -c -o /tmp/diagclang_h.o /tmp/diagclang_h.c > "${DIAG_TMP}/e2b.out" 2> "${DIAG_TMP}/e2b.err"
    dg "step1.ftime_compileonly_rc" "$?"
    dg "step1.ftime_compileonly_err_head" "$(err_head "${DIAG_TMP}/e2b.err")"
    dg "step1.compileonly_posix_spawn" "$(has_posix_spawn "${DIAG_TMP}/e2b.err")"

    # ---- 第 2 步：装 gcc/gcc-c++，同样三条再来一次 ----
    dnf install -y gcc gcc-c++ > "${DIAG_TMP}/install2.log" 2>&1
    dg "step2.install_rc" "$?"
    dg "step2.installed_pkgs" "$(grep -E '^Installing:' "${DIAG_TMP}/install2.log" 2>/dev/null | awk '{print $2}' | head -n 12 | tr '\n' ' ')"
    dg "step2.rpm_gcc" "$(rpm_line gcc)"
    dg "step2.rpm_gcc16" "$(rpm_line gcc16)"
    dg "step2.rpm_gcc_cpp" "$(rpm_line gcc-c++)"
    dg "step2.rpm_binutils" "$(rpm_line binutils)"
    dg "step2.rpm_libgcc_s" "$(rpm_line libgcc-s)"
    local crt2
    crt2=$(ls /usr/lib/gcc/riscv64-openruyi-linux/*/crtbeginS.o 2>/dev/null | head -n2 | tr '\n' ' ')
    dg "step2.crtbeginS" "${crt2:-ABSENT}"

    clang -o /tmp/diagclang_h /tmp/diagclang_h.c > "${DIAG_TMP}/e3.out" 2> "${DIAG_TMP}/e3.err"
    dg "step2.link_rc" "$?"
    dg "step2.link_err_head" "$(err_head "${DIAG_TMP}/e3.err")"

    clang -ftime-report /tmp/diagclang_h.c > "${DIAG_TMP}/e4a.out" 2> "${DIAG_TMP}/e4a.err"
    dg "step2.ftime_link_rc" "$?"
    dg "step2.ftime_link_err_head" "$(err_head "${DIAG_TMP}/e4a.err")"
    dg "step2.posix_spawn" "$(has_posix_spawn "${DIAG_TMP}/e4a.err")"

    clang -ftime-report -c -o /tmp/diagclang_h.o /tmp/diagclang_h.c > "${DIAG_TMP}/e4b.out" 2> "${DIAG_TMP}/e4b.err"
    dg "step2.ftime_compileonly_rc" "$?"
    dg "step2.ftime_compileonly_err_head" "$(err_head "${DIAG_TMP}/e4b.err")"
    dg "step2.compileonly_posix_spawn" "$(has_posix_spawn "${DIAG_TMP}/e4b.err")"

    # ---- 第 3 步：gcc16 是否声明 binutils（只查不删）----
    local req
    req=$(dnf repoquery --requires gcc16 2>/dev/null | grep -i '^binutils' | head -n2 | tr '\n' ' ')
    if [ -z "$req" ]; then
        req="NONE"
    fi
    dg "step3.gcc16_requires_binutils" "${req}"
    dg "step3.which_gcc" "$(command -v gcc 2>/dev/null || echo ABSENT)"
    dg "step3.which_ld" "$(command -v ld 2>/dev/null || echo ABSENT)"

    LOG_INFO "Finish of diagnostics."
}

function post_test() {
    LOG_INFO "Start environment cleanup."
    rm -rf /tmp/diagclang_h /tmp/diagclang_h.c /tmp/diagclang_h.o
    LOG_INFO "Finish environment cleanup!"
}

main "$@"
