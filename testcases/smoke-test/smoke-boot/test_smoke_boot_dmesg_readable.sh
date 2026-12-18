#!/usr/bin/bash

# Copyright (c) 2026. openRuyi contributors. ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY, OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.

# #############################################
# @Author    :   openruyi-autotest
# @Contact   :   openruyi@osssc.ac.cn
# @Date      :   2026-12-18
# @License   :   Mulan PSL v2
# @Desc      :   Smoke test: the kernel ring buffer is readable without restriction
# @TC        :   TC-SMOKE-BOOT-09
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_boot_dmesg_readable"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    dmesg >"${TEST_DIR}/dmesg.log" 2>"${TEST_DIR}/dmesg.err"
    dmesg_rc=$?
    lines=$(grep -c . "${TEST_DIR}/dmesg.log")
    denied=$(grep -icE 'permission denied|operation not permitted' "${TEST_DIR}/dmesg.err")

    test "${dmesg_rc}" -eq 0 && test "${lines}" -gt 10 && test "${denied}" -eq 0
    CHECK_RESULT $? 0 0 "dmesg 应可读且输出多行内核日志, 实际: rc=${dmesg_rc} lines=${lines} stderr='$(cat "${TEST_DIR}/dmesg.err")'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
