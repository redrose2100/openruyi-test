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
# @Desc      :   Smoke test: ip addr output parses and loopback keeps 127.0.0.1/8
# @TC        :   TC-SMOKE-NET-05
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_net_ip_addr_parse"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    ip -o addr show >"${TEST_DIR}/addr.log" 2>"${TEST_DIR}/ip.err"
    ip_rc=$?
    lo_line=$(grep -E '^[0-9]+: lo ' "${TEST_DIR}/addr.log" | grep 'inet 127.0.0.1/8' | head -n 1)
    inet_lines=$(grep -c ' inet[6]\? ' "${TEST_DIR}/addr.log")
    malformed=$(awk '!/ (inet|inet6) / {print}' "${TEST_DIR}/addr.log" | wc -l)

    test "${ip_rc}" -eq 0 && test -n "${lo_line}" && test "${inet_lines}" -ge 1 && test "${malformed}" -eq 0
    CHECK_RESULT $? 0 0 "ip addr 应可解析、lo 保持 127.0.0.1/8 且每行都带地址族, 实际: rc=${ip_rc} lo='${lo_line}' inet_lines=${inet_lines} malformed=${malformed} stderr='$(cat "${TEST_DIR}/ip.err")'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
