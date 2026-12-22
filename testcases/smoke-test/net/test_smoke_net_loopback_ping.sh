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
# @Desc      :   Smoke test: the loopback address answers a single ICMP echo request
# @TC        :   TC-SMOKE-NET-03
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_net_loopback_ping"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    ping -c 1 -W 2 127.0.0.1 >"${TEST_DIR}/ping.log" 2>"${TEST_DIR}/ping.err"
    ping_rc=$?
    received=$(grep -cE '(1 received|1 packets received)' "${TEST_DIR}/ping.log")
    transmitted=$(grep -cE '1 packets transmitted' "${TEST_DIR}/ping.log")

    test "${ping_rc}" -eq 0 && test "${transmitted}" -ge 1 && test "${received}" -ge 1
    CHECK_RESULT $? 0 0 "ping 127.0.0.1 应发送 1 个并收到 1 个回包, 实际: rc=${ping_rc} transmitted_marker=${transmitted} received_marker=${received} output='$(tr '\n' '|' <"${TEST_DIR}/ping.log")' stderr='$(cat "${TEST_DIR}/ping.err")'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
