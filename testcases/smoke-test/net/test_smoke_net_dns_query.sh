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
# @Desc      :   Smoke test: the configured resolver is present and reachable at L3
# @TC        :   TC-SMOKE-NET-11
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_net_dns_query"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    # 只验"配了 nameserver 且路由可达"，不做外网 DNS 查询：用例不得依赖外站。
    cp /etc/resolv.conf "${TEST_DIR}/resolv.conf" 2>"${TEST_DIR}/cp.err"
    ns=$(awk '$1 == "nameserver" {print $2; exit}' "${TEST_DIR}/resolv.conf" 2>/dev/null)
    route_line=""
    route_rc=1
    if [ -n "${ns}" ]; then
        route_line=$(ip route get "${ns}" 2>&1)
        route_rc=$?
    fi

    test -n "${ns}" && test "${route_rc}" -eq 0
    CHECK_RESULT $? 0 0 "resolv.conf 应有 nameserver 且到它的路由可解析, 实际: nameserver='${ns}' route_rc=${route_rc} route='${route_line}' resolv='$(tr '\n' '|' <"${TEST_DIR}/resolv.conf" 2>/dev/null)'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
