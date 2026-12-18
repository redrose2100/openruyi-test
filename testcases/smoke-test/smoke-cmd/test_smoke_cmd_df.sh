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
# @Date      :   2026-12-18
# @License   :   Mulan PSL v2
# @Desc      :   Smoke test: df -P reports numeric usage fields for the root filesystem
# @TC        :   TC-SMOKE-CMD-10
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_cmd_df"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    df -P / >"${TEST_DIR}/df.log" 2>&1
    df_rc=$?
    line=$(grep -v '^Filesystem' "${TEST_DIR}/df.log" | head -n 1)
    blocks=$(printf '%s' "${line}" | awk '{print $2}')
    available=$(printf '%s' "${line}" | awk '{print $4}')
    use_percent=$(printf '%s' "${line}" | awk '{print $5}' | tr -d '%')
    mount_point=$(printf '%s' "${line}" | awk '{print $6}')

    test "${df_rc}" -eq 0 && test "${blocks:-0}" -gt 0 2>/dev/null && test "${available:-0}" -gt 0 2>/dev/null &&
        test "${use_percent:-x}" -ge 0 2>/dev/null && test "${use_percent:-x}" -le 100 2>/dev/null && test "${mount_point}" = "/"
    CHECK_RESULT $? 0 0 "df -P / 应给出 1K 块、可用块和 0-100 的使用率, 实际: rc=${df_rc} line='${line}' blocks='${blocks}' available='${available}' use='${use_percent}' mount='${mount_point}'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
