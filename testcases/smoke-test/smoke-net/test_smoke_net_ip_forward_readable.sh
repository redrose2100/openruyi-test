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
# @Desc      :   Smoke test: ip_forward is readable, boolean and consistent with sysctl
# @TC        :   TC-SMOKE-NET-10
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_net_ip_forward_readable"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    file_value=$(tr -d '[:space:]' <"/proc/sys/net/ipv4/ip_forward")
    sysctl -n net.ipv4.ip_forward >"${TEST_DIR}/sysctl.log" 2>"${TEST_DIR}/sysctl.err"
    sysctl_rc=$?
    sysctl_value=$(tr -d '[:space:]' <"${TEST_DIR}/sysctl.log")

    test "${sysctl_rc}" -eq 0 && test "${file_value}" = "${sysctl_value}" &&
        printf '%s\n' "${file_value}" | grep -qxE '[01]'
    CHECK_RESULT $? 0 0 "ip_forward 应为 0/1 且 sysctl 与 /proc/sys 一致, 实际: file='${file_value}' sysctl='${sysctl_value}' rc=${sysctl_rc} stderr='$(cat "${TEST_DIR}/sysctl.err")'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
