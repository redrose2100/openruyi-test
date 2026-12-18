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
# @Desc      :   Smoke test: at least one non-loopback interface is administratively up
# @TC        :   TC-SMOKE-NET-01
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_net_iface_up"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    ip -o link show up >"${TEST_DIR}/up.log" 2>"${TEST_DIR}/ip.err"
    ip_rc=$?
    up_ifaces=$(awk -F': ' '{print $2}' "${TEST_DIR}/up.log" | grep -vx 'lo' | grep -c .)
    first_iface=$(awk -F': ' '{print $2}' "${TEST_DIR}/up.log" | grep -vx 'lo' | head -n 1)
    state=$(ip -o link show "${first_iface}" 2>/dev/null | grep -o 'state [A-Z]*')

    test "${ip_rc}" -eq 0 && test "${up_ifaces}" -ge 1 && test "${state}" = "state UP"
    CHECK_RESULT $? 0 0 "应至少有一个非 lo 网卡处于 UP, 实际: rc=${ip_rc} up_ifaces=${up_ifaces} first='${first_iface}' state='${state}' stderr='$(cat "${TEST_DIR}/ip.err")'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
