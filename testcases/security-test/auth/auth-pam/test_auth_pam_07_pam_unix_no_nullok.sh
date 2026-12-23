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
# @Desc      :   Security test: no PAM auth line passes nullok to pam_unix (empty passwords never authenticate)
# @TC        :   TC-SEC-AP-07
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/security_auth_pam_07_pam_unix_no_nullok"

# 判据：所有 /etc/pam.d 下的 auth 行里，pam_unix.so 不得带 nullok 选项。
# nullok 让"空口令账号"可以用空口令通过认证；它没有 root 例外——root 的免密路径
# 由 pam_rootok 负责（AP-09 单独判），给 pam_unix 加 nullok 不会让 root 更安全，
# 只会让所有空口令账号变成可登录。nullok_secure 是另一个 token，按行内精确 token 比较，
# 不会被误当成 nullok，也不会被漏掉。
function nullok_hits() {
    local pam_dir=$1
    local f
    for f in "${pam_dir}"/*; do
        [ -f "${f}" ] || continue
        timeout 20 awk -v file="${f}" '
            /^[[:space:]]*#/ { next }
            tolower($1) == "auth" && $0 ~ /pam_unix\.so/ {
                for (i = 2; i <= NF; i++) {
                    if ($i == "nullok") { printf "%s:%d:%s\n", file, NR, $0 }
                }
            }
        ' "${f}"
    done
}

function unix_auth_lines() {
    local pam_dir=$1
    local f
    for f in "${pam_dir}"/*; do
        [ -f "${f}" ] || continue
        timeout 20 awk '
            /^[[:space:]]*#/ { next }
            tolower($1) == "auth" && $0 ~ /pam_unix\.so/ { n++ }
            END { print n + 0 }
        ' "${f}"
    done
}

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    if [ "$(timeout 10 id -u)" -ne 0 ]; then
        LOG_ERROR "前置校验失败: 需要 root 读 /etc/pam.d (期望 uid=0, 实测 uid=$(timeout 10 id -u))"
        exit 1
    fi
    if [ ! -d /etc/pam.d ]; then
        LOG_ERROR "前置校验失败: /etc/pam.d 不存在 (期望 pam 提供, 实测缺失)"
        exit 1
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    nullok_hits /etc/pam.d >"${TEST_DIR}/nullok.list"
    hit_count=$(timeout 10 wc -l <"${TEST_DIR}/nullok.list")
    # 正对照：全盘扫不到任何 auth pam_unix 行时，"0 条 nullok"没有意义（解析塌缩），判红。
    unix_lines=$(unix_auth_lines /etc/pam.d | timeout 20 awk '{ n += $1 } END { print n + 0 }')
    LOG_INFO "auth pam_unix 行 ${unix_lines} 条, 带 nullok 的 ${hit_count} 条: $(timeout 10 tr '\n' ' ' <"${TEST_DIR}/nullok.list")"

    verdict=0
    [ "${hit_count}" -eq 0 ] || verdict=1
    [ "${unix_lines}" -ge 1 ] || verdict=1

    test "${verdict}" -eq 0
    CHECK_RESULT $? 0 0 "object=/etc/pam.d 里 pam_unix.so 的 auth 行 expected 0 条带 nullok (共 ${unix_lines} 条 auth pam_unix 行) actual ${hit_count} 条: $(timeout 10 tr '\n' ' ' <"${TEST_DIR}/nullok.list")"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
