#!/usr/bin/bash

# Copyright (c) 2026. openRuyi contributors. ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.

# #############################################
# @Author    :   openruyi-autotest
# @Contact   :   openruyi@osssc.ac.cn
# @Date      :   2026-12-23
# @License   :   Mulan PSL v2
# @Desc      :   Security test: sudoers has no NOPASSWD: ALL and no non-wheel group granted ALL=(ALL) ALL
# @TC        :   TC-SEC-APR-01
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=180
TEST_DIR="/tmp/security_auth_privilege_01_sudoers_wide_grants"

# 判据（逐文件扫 /etc/sudoers 与 /etc/sudoers.d/*，跳过注释与续行）：
#   * 出现 `NOPASSWD:` 且命令位是 ALL          -> 免密提权到任意命令，判红；
#   * 首字段是组（% 开头）且不是 %wheel，
#     并授予 ALL=(ALL) ALL / ALL=(ALL:ALL) ALL -> 普通组拿到全量 root，判红。
# %wheel 是发行版按设计给的 sudo 组，收紧与否由 AP-05 的 su/pam_wheel 单独判，
# 这里把它当"设计内"；其余组一律不放行。
function sudoers_files() {
    printf '%s\n' /etc/sudoers
    if [ -d /etc/sudoers.d ]; then
        local f
        for f in /etc/sudoers.d/*; do
            [ -f "${f}" ] && printf '%s\n' "${f}"
        done
    fi
}

function wide_grants() {
    local f
    for f in "$@"; do
        timeout 20 awk -v file="${f}" '
            {
                line = $0
                sub(/^[ \t]+/, "", line)
                if (line == "" || line ~ /^#/) { next }
            }
            line ~ /NOPASSWD:/ && line ~ /NOPASSWD:[ \t]*ALL[ \t]*$/ {
                printf "NOPASSWD_ALL %s: %s\n", file, line
                next
            }
            {
                first = line
                sub(/[ \t].*$/, "", first)
                if (first ~ /^%/ && first != "%wheel" &&
                    line ~ /ALL[ \t]*=[ \t]*\((ALL|ALL:ALL)\)[ \t]*ALL/) {
                    printf "GROUP_ALL %s: %s\n", file, line
                }
            }
        ' "${f}"
    done
}

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    if [ "$(timeout 10 id -u)" -ne 0 ]; then
        LOG_ERROR "前置校验失败: 需要 root 读 sudoers (期望 uid=0, 实测 uid=$(timeout 10 id -u))"
        exit 1
    fi
    if [ ! -f /etc/sudoers ]; then
        ( DNF_INSTALL "sudo" )
        install_rc=$?
        if [ ! -f /etc/sudoers ]; then
            LOG_ERROR "前置校验失败: /etc/sudoers 不存在且装 sudo 后仍未生成 (DNF_INSTALL rc=${install_rc}; dnf list --available sudo 原文: $(timeout 90 dnf list --available sudo 2>&1 | timeout 10 head -n 5 | timeout 10 tr '\n' ' '))"
            exit 1
        fi
        touch "${TEST_DIR}/sudo_installed"
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    mapfile -t files < <(sudoers_files)
    LOG_INFO "参与断言的 sudoers 文件 ${#files[@]} 个: ${files[*]}"
    wide_grants "${files[@]}" >"${TEST_DIR}/wide.list"
    wide_count=$(timeout 10 wc -l <"${TEST_DIR}/wide.list")
    if [ "${wide_count}" -gt 0 ]; then
        LOG_INFO "宽泛授权 ${wide_count} 条:"$'\n'"$(timeout 10 cat "${TEST_DIR}/wide.list")"
    fi
    # 正对照：至少要读到一个非注释的有效行，否则"0 条宽泛授权"可能是文件没读进来。
    effective_lines=$(timeout 20 awk '!/^[[:space:]]*#/ && NF' "${files[@]}" | timeout 10 wc -l)

    verdict=0
    [ "${wide_count}" -eq 0 ] || verdict=1
    [ "${effective_lines:-0}" -ge 1 ] || verdict=1

    test "${verdict}" -eq 0
    CHECK_RESULT $? 0 0 "object=sudoers 宽泛授权 expected 0 条 (NOPASSWD: ALL / 非 wheel 组 ALL=(ALL) ALL) actual ${wide_count} 条(有效行 ${effective_lines:-0}): $(timeout 10 tr '\n' ' ' <"${TEST_DIR}/wide.list")"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    if [ -f "${TEST_DIR}/sudo_installed" ]; then
        DNF_REMOVE
    fi
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

# 离线自证：喂 fixture 给同一个判定函数，证明"宽泛授权必须判红、%wheel 不判红"。
# mugen 以 `bash <本文件>` 无参数调用，不会进入这个分支。
function sudoers_selftest() {
    local tmp failures=0
    tmp=$(mktemp -d)

    # 1) 默认形态：root 全权、wheel 全权、无 NOPASSWD -> 必须绿
    printf '%s\n' 'root ALL=(ALL) ALL' '%wheel ALL=(ALL) ALL' '# %wheel ALL=(ALL) NOPASSWD: ALL' >"${tmp}/clean"
    wide_grants "${tmp}/clean" >"${tmp}/wide1"
    if [ ! -s "${tmp}/wide1" ]; then
        printf 'PASS 用例1(默认形态应绿): 0 条\n'
    else
        printf 'FAIL 用例1(默认形态应绿): %s\n' "$(tr '\n' ' ' <"${tmp}/wide1")"
        failures=$((failures + 1))
    fi

    # 2) NOPASSWD: ALL -> 必须判红
    printf '%s\n' 'openruyi ALL=(ALL) NOPASSWD: ALL' >"${tmp}/nopasswd"
    wide_grants "${tmp}/nopasswd" >"${tmp}/wide2"
    if grep -q 'NOPASSWD_ALL' "${tmp}/wide2"; then
        printf 'PASS 用例2(NOPASSWD: ALL 应红): %s\n' "$(tr '\n' ' ' <"${tmp}/wide2")"
    else
        printf 'FAIL 用例2(NOPASSWD: ALL 应红): hits=(%s)\n' "$(tr '\n' ' ' <"${tmp}/wide2")"
        failures=$((failures + 1))
    fi

    # 3) 普通组拿到 ALL=(ALL) ALL -> 必须判红
    printf '%s\n' '%admins ALL=(ALL) ALL' >"${tmp}/group"
    wide_grants "${tmp}/group" >"${tmp}/wide3"
    if grep -q 'GROUP_ALL' "${tmp}/wide3"; then
        printf 'PASS 用例3(非 wheel 组全权应红): %s\n' "$(tr '\n' ' ' <"${tmp}/wide3")"
    else
        printf 'FAIL 用例3(非 wheel 组全权应红): hits=(%s)\n' "$(tr '\n' ' ' <"${tmp}/wide3")"
        failures=$((failures + 1))
    fi

    rm -rf "${tmp}"
    if [ "${failures}" -ne 0 ]; then
        printf '自测失败: %s 项与预期不符\n' "${failures}"
        return 1
    fi
    printf '自测通过: 3/3\n'
    return 0
}

case "${1:-}" in
    --fixture-selftest)
        sudoers_selftest
        exit $?
        ;;
esac

main "$@"
