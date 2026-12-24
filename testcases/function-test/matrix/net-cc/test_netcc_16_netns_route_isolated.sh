#!/usr/bin/bash

# Copyright (c) 2026. openRuyi contributors. ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-24
# @License: Mulan PSL v2
# @Desc   : net-cc 16: a route added inside a netns stays invisible in the host table
# @TC     : TC-FT-NETCC-16

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_net.sh"

EXECUTE_T=180
TEST_DIR="/tmp/ft_w5_netcc_16"
ROUTE="198.51.100.0/24"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    w5_require_tools ip
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    w5_ns_add ftcc16
    ip -n ftcc16 link set lo up
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    host_before=$(ip route show 2>/dev/null | grep -F -c -- "${ROUTE}")
    ip -n ftcc16 route add "${ROUTE}" dev lo >"${TEST_DIR}/add.log" 2>&1
    add_rc=$?
    ns_has=$(ip -n ftcc16 route show 2>/dev/null | grep -F -c -- "${ROUTE}")
    host_after=$(ip route show 2>/dev/null | grep -F -c -- "${ROUTE}")
    host_routes=$(ip route show 2>/dev/null | tr '\n' '|')
    LOG_INFO "add_rc=${add_rc} host_before=${host_before} ns_has=${ns_has} host_after=${host_after} host_routes='${host_routes}' add_log='$(w5_evidence "${TEST_DIR}/add.log")'"

    assert_eq "add_rc=${add_rc} ns_has_route=${ns_has} host_before=${host_before} host_after=${host_after}" \
        "add_rc=0 ns_has_route=1 host_before=0 host_after=0" \
        "a route configured inside the namespace must be visible there and never leak into the host table"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    w5_ns_down
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
