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
# @Date      :   2026-12-26
# @License   :   Mulan PSL v2
# @Desc      :   Smoke test: kernel log is readable through journalctl -k
# @TC        :   TC-SMOKE-LOG-12
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_log_journalctl_kernel"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    journalctl -k -n 5 --no-pager >"${TEST_DIR}/klog.log" 2>"${TEST_DIR}/klog.err"
    klog_rc=$?
    lines=$(grep -c . "${TEST_DIR}/klog.log")

    test "${klog_rc}" -eq 0 && test "${lines}" -ge 1
    CHECK_RESULT $? 0 0 "journalctl -k 应可读出内核日志, 实际: rc=${klog_rc} lines=${lines} output='$(tr '\n' '|' <"${TEST_DIR}/klog.log")' stderr='$(tr '\n' '|' <"${TEST_DIR}/klog.err")'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
