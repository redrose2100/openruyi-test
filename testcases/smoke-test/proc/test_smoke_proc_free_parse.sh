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
# @Desc      :   Smoke test: free -k agrees with /proc/meminfo MemTotal and MemAvailable
# @TC        :   TC-SMOKE-PROC-03
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_proc_free_parse"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    free -k >"${TEST_DIR}/free.log" 2>"${TEST_DIR}/free.err"
    free_rc=$?
    free_total=$(awk '$1 == "Mem:" {print $2}' "${TEST_DIR}/free.log")
    free_available=$(awk '$1 == "Mem:" {print $7}' "${TEST_DIR}/free.log")
    proc_total=$(awk '/^MemTotal:/ {print $2}' /proc/meminfo)
    proc_available=$(awk '/^MemAvailable:/ {print $2}' /proc/meminfo)

    test "${free_rc}" -eq 0 && test -n "${free_total}" && test "${free_total}" = "${proc_total}" &&
        test "${free_available}" -gt 0 2>/dev/null && test "${free_available}" -le "${free_total}" 2>/dev/null &&
        test "${proc_available}" -le "${proc_total}" 2>/dev/null
    CHECK_RESULT $? 0 0 "free -k 的 MemTotal 应与 /proc/meminfo 相等且 Available 为正且不超 Total, 实际: free='${free_total}/${free_available}' proc='${proc_total}/${proc_available}' rc=${free_rc} stderr='$(cat "${TEST_DIR}/free.err")'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
