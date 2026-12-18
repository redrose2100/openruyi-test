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
# @Desc      :   Smoke test: the root filesystem keeps usable free space
# @TC        :   TC-SMOKE-FS-05
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_fs_df_root_usage"
MAX_USAGE=95

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    df -P / >"${TEST_DIR}/df.log" 2>"${TEST_DIR}/df.err"
    df_rc=$?
    usage=$(awk 'NR == 2 {print $5}' "${TEST_DIR}/df.log" | tr -d '%')
    available=$(awk 'NR == 2 {print $4}' "${TEST_DIR}/df.log")
    filesystem=$(awk 'NR == 2 {print $1}' "${TEST_DIR}/df.log")

    test "${df_rc}" -eq 0 && test "${usage}" -ge 0 2>/dev/null && test "${usage}" -le "${MAX_USAGE}" 2>/dev/null && test "${available}" -gt 0 2>/dev/null
    CHECK_RESULT $? 0 0 "根文件系统使用率应不高于 ${MAX_USAGE}% 且仍有可用块, 实际: rc=${df_rc} filesystem='${filesystem}' usage='${usage}%' available='${available}kB' stderr='$(cat "${TEST_DIR}/df.err")'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
