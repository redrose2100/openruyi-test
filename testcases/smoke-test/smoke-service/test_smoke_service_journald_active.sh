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
# @Desc      :   Smoke test: systemd-journald is active and owns a live journal socket
# @TC        :   TC-SMOKE-SERVICE-04
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_service_journald_active"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    state=$(systemctl is-active systemd-journald.service 2>"${TEST_DIR}/active.err")
    socket_state=$(systemctl is-active systemd-journald.socket 2>/dev/null)
    journal_dir=$(test -d /var/log/journal && echo persistent || echo volatile)

    test "${state}" = "active" && test "${socket_state}" = "active" && test -w /run/systemd/journal
    CHECK_RESULT $? 0 0 "systemd-journald 服务与 socket 应为 active 且日志目录可写, 实际: service='${state}' socket='${socket_state}' storage='${journal_dir}' stderr='$(cat "${TEST_DIR}/active.err")'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
