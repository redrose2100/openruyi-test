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
# @Desc      :   Smoke test: systemd reports a finished startup (running or degraded)
# @TC        :   TC-SMOKE-BOOT-11
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_boot_startup_finished"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    systemctl is-system-running >"${TEST_DIR}/state.log" 2>"${TEST_DIR}/state.err"
    state_rc=$?
    state=$(tr -d '\r\n' <"${TEST_DIR}/state.log")
    # degraded 表示启动已完成但有 unit 失败：启动本身完成，故不判红，只记录条数。
    degraded_units=$(systemctl list-units --state=failed --no-legend --no-pager 2>/dev/null | grep -c .)
    finished=$(journalctl -b -o cat --no-pager 2>/dev/null | grep -c 'Startup finished')
    LOG_INFO "degraded_units=${degraded_units} state=${state}"

    case "${state}" in
    running | degraded) state_ok=0 ;;
    *) state_ok=1 ;;
    esac
    test "${state_ok}" -eq 0 && test "${finished}" -ge 1
    CHECK_RESULT $? 0 0 "systemd 应报告启动完成(is-system-running 为 running 或 degraded 且日志有 Startup finished), 实际: rc=${state_rc} state='${state}' startup_finished=${finished} failed_units=${degraded_units} output='$(tr '\n' '|' <"${TEST_DIR}/state.log")' stderr='$(tr '\n' '|' <"${TEST_DIR}/state.err")'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
