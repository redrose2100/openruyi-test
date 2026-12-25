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
# @Desc      :   Smoke test: pgrep finds a background process by name, and stops finding it after kill
# @TC        :   TC-SMOKE-PROC-13
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=120
TEST_DIR="/tmp/smoke_proc_pgrep"
BG_PID=""

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    sleep 60 &
    BG_PID=$!
    sleep 1
    pgrep -x sleep >"${TEST_DIR}/found.log" 2>"${TEST_DIR}/pgrep.err"
    pgrep_rc=$?
    found_self=$(grep -cxF "${BG_PID}" "${TEST_DIR}/found.log")

    kill "${BG_PID}" 2>>"${TEST_DIR}/pgrep.err"
    wait "${BG_PID}" 2>/dev/null
    gone_pid="${BG_PID}"
    BG_PID=""
    sleep 1
    pgrep -x sleep >"${TEST_DIR}/after.log" 2>>"${TEST_DIR}/pgrep.err" || true
    still_there=$(grep -cxF "${gone_pid}" "${TEST_DIR}/after.log")

    test "${pgrep_rc}" -eq 0 && test "${found_self}" -ge 1 && test "${still_there}" -eq 0
    CHECK_RESULT $? 0 0 "pgrep -x 应能按名字找到后台 sleep 进程, kill 后应消失, 实际: pgrep_rc=${pgrep_rc} pid=${gone_pid} matched_before=${found_self} matched_after_kill=${still_there} found='$(tr '\n' '|' <"${TEST_DIR}/found.log")' after='$(tr '\n' '|' <"${TEST_DIR}/after.log")' stderr='$(tr '\n' '|' <"${TEST_DIR}/pgrep.err")'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    [ -n "${BG_PID}" ] && kill -9 "${BG_PID}" 2>/dev/null
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
