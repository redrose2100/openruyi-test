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
# @Desc      :   Smoke test: timedatectl reports clock, timezone and sync status
# @TC        :   TC-SMOKE-LOG-07
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_boot_timedatectl"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    timedatectl >"${TEST_DIR}/timedatectl.log" 2>"${TEST_DIR}/timedatectl.err"
    timedatectl_rc=$?
    local_time=$(grep -c 'Local time:' "${TEST_DIR}/timedatectl.log")
    time_zone=$(grep -c 'Time zone:' "${TEST_DIR}/timedatectl.log")
    synchronized=$(grep -c 'System clock synchronized:' "${TEST_DIR}/timedatectl.log")

    test "${timedatectl_rc}" -eq 0 && test "${local_time}" -eq 1 && test "${time_zone}" -eq 1 && test "${synchronized}" -eq 1
    CHECK_RESULT $? 0 0 "timedatectl 应输出本地时间/时区/同步状态三行, 实际: rc=${timedatectl_rc} local=${local_time} zone=${time_zone} synced=${synchronized} output='$(tr '\n' '|' <"${TEST_DIR}/timedatectl.log")' stderr='$(cat "${TEST_DIR}/timedatectl.err")'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
