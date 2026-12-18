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
# @Desc      :   Smoke test: every main table route has a valid destination and a device
# @TC        :   TC-SMOKE-NET-06
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_net_ip_route_parse"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    ip -o route show >"${TEST_DIR}/route.log" 2>"${TEST_DIR}/ip.err"
    ip_rc=$?
    routes=$(grep -c . "${TEST_DIR}/route.log")
    invalid=$(awk '$1 !~ /^(default|broadcast|local|unreachable|prohibit|blackhole|throw|multicast|anycast|nat|[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+(\/[0-9]+)?|[0-9a-fA-F:]+\/[0-9]+)$/ {print}' "${TEST_DIR}/route.log" | wc -l)
    without_dev=$(awk '{found = 0; for (i = 1; i <= NF; i++) if ($i == "dev") found = 1; if (!found) print}' "${TEST_DIR}/route.log" | wc -l)

    test "${ip_rc}" -eq 0 && test "${routes}" -ge 2 && test "${invalid}" -eq 0 && test "${without_dev}" -eq 0
    CHECK_RESULT $? 0 0 "主路由表应不少于 2 条且每条都有合法目标和 dev, 实际: rc=${ip_rc} routes=${routes} invalid=${invalid} without_dev=${without_dev} sample='$(head -n 3 "${TEST_DIR}/route.log" | tr '\n' '|')' stderr='$(cat "${TEST_DIR}/ip.err")'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
