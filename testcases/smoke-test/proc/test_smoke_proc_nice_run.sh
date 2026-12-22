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
# @Desc      :   Smoke test: nice applies the requested priority to a child process
# @TC        :   TC-SMOKE-PROC-06
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_proc_nice_run"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    nice -n 10 sh -c 'cat /proc/self/stat' >"${TEST_DIR}/stat_niced.log" 2>"${TEST_DIR}/nice.err"
    nice_rc=$?
    sh -c 'cat /proc/self/stat' >"${TEST_DIR}/stat_default.log" 2>>"${TEST_DIR}/nice.err"
    default_rc=$?
    niced_priority=$(awk '{print $19}' "${TEST_DIR}/stat_niced.log")
    default_priority=$(awk '{print $19}' "${TEST_DIR}/stat_default.log")

    test "${nice_rc}" -eq 0 && test "${default_rc}" -eq 0 && test "${niced_priority}" = "10" && test "${default_priority}" = "0"
    CHECK_RESULT $? 0 0 "nice -n 10 子进程优先级应为 10、默认为 0, 实际: nice_rc=${nice_rc} niced='${niced_priority}' default='${default_priority}' stderr='$(cat "${TEST_DIR}/nice.err")'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
