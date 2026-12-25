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
# @Desc      :   Smoke test: systemctl daemon-reload succeeds and leaves systemd responsive
# @TC        :   TC-SMOKE-SERVICE-13
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_service_daemon_reload"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    systemctl daemon-reload >"${TEST_DIR}/reload.log" 2>"${TEST_DIR}/reload.err"
    reload_rc=$?
    # daemon-reload 是装包/改用例后的必经动作；reload 后 systemd 必须仍能应答。
    state=$(systemctl is-system-running 2>/dev/null)
    state_len=${#state}

    test "${reload_rc}" -eq 0 && test "${state_len}" -ge 1
    CHECK_RESULT $? 0 0 "systemctl daemon-reload 应成功且 reload 后 systemd 仍可应答, 实际: reload_rc=${reload_rc} is-system-running='${state}' stderr='$(tr '\n' '|' <"${TEST_DIR}/reload.err")'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
