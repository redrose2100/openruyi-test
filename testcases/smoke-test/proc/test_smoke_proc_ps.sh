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
# @Desc      :   Smoke test: ps enumerates all processes and sees pid 1
# @TC        :   TC-SMOKE-PROC-01
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_proc_ps"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    ps -e -o pid= >"${TEST_DIR}/pids.log" 2>"${TEST_DIR}/ps.err"
    ps_rc=$?
    pid_count=$(grep -cE '^[[:space:]]*[0-9]+$' "${TEST_DIR}/pids.log")
    pid1=$(ps -p 1 -o pid= 2>>"${TEST_DIR}/ps.err" | tr -d ' ')

    test "${ps_rc}" -eq 0 && test "${pid_count}" -ge 10 && test "${pid1}" = "1"
    CHECK_RESULT $? 0 0 "ps 应列出不少于 10 个进程且包含 pid 1, 实际: rc=${ps_rc} count=${pid_count} pid1='${pid1}' stderr='$(cat "${TEST_DIR}/ps.err")'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
