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
# @Desc      :   Smoke test: the main routing table has a default route with a gateway
# @TC        :   TC-SMOKE-NET-02
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_net_default_route"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    ip route show default >"${TEST_DIR}/default.log" 2>"${TEST_DIR}/route.err"
    route_rc=$?
    default_count=$(grep -c '^default' "${TEST_DIR}/default.log")
    gateway=$(awk '/^default/ {for (i = 1; i <= NF; i++) if ($i == "via") print $(i + 1)}' "${TEST_DIR}/default.log" | head -n 1)
    dev=$(awk '/^default/ {for (i = 1; i <= NF; i++) if ($i == "dev") print $(i + 1)}' "${TEST_DIR}/default.log" | head -n 1)

    test "${route_rc}" -eq 0 && test "${default_count}" -ge 1 && test -n "${gateway}" && test -n "${dev}"
    CHECK_RESULT $? 0 0 "默认路由应存在并带 via 网关与 dev 网卡, 实际: rc=${route_rc} count=${default_count} gateway='${gateway}' dev='${dev}' stderr='$(cat "${TEST_DIR}/route.err")'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
