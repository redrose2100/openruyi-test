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
# @Desc      :   Smoke test: signal 0 probes a child, SIGTERM ends it and it disappears
# @TC        :   TC-SMOKE-PROC-07
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_proc_kill_self_check"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    sleep 300 &
    victim=$!
    kill -0 "${victim}" 2>"${TEST_DIR}/kill.err"
    probe_rc=$?
    kill -TERM "${victim}" 2>>"${TEST_DIR}/kill.err"
    term_rc=$?
    wait "${victim}" 2>/dev/null
    wait_rc=$?
    sleep 1
    kill -0 "${victim}" 2>>"${TEST_DIR}/kill.err"
    gone_rc=$?
    proc_gone=1
    test -d "/proc/${victim}" || proc_gone=0

    test "${probe_rc}" -eq 0 && test "${term_rc}" -eq 0 && test "${gone_rc}" -ne 0 && test "${proc_gone}" -eq 0
    CHECK_RESULT $? 0 0 "kill 探测应成功、SIGTERM 后进程应消失, 实际: probe_rc=${probe_rc} term_rc=${term_rc} wait_rc=${wait_rc} probe_after=${gone_rc} proc_exists=$(test -d "/proc/${victim}" && echo yes || echo no) stderr='$(cat "${TEST_DIR}/kill.err")'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    proc_kill_pids $(proc_pids_by_cmdline 'sleep 300')
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
