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
# @Desc      :   Smoke test: IPv6 stack is enabled and loopback address exists
# @TC        :   TC-SMOKE-NET-12
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_net_ipv6_addr"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    ip -6 addr show >"${TEST_DIR}/v6.log" 2>"${TEST_DIR}/v6.err"
    v6_rc=$?
    loopback=$(grep -c '::1/128' "${TEST_DIR}/v6.log")
    disabled=$(cat /proc/sys/net/ipv6/conf/all/disable_ipv6 2>/dev/null)

    test "${v6_rc}" -eq 0 && test "${loopback}" -ge 1
    CHECK_RESULT $? 0 0 "IPv6 应可用且存在 ::1/128, 实际: rc=${v6_rc} loopback_hits=${loopback} all.disable_ipv6='${disabled}' output='$(tr '\n' '|' <"${TEST_DIR}/v6.log")' stderr='$(tr '\n' '|' <"${TEST_DIR}/v6.err")'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
