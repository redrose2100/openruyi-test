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
# @Desc   : net-cc 15: two namespaces can both own 127.0.0.1 without conflicting
# @TC     : TC-FT-NETCC-15

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_net.sh"

EXECUTE_T=180
TEST_DIR="/tmp/ft_w5_netcc_15"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    w5_require_tools ip ping
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    w5_ns_add ftcc15
    ip -n ftcc15 link set lo up
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    host_addr=$(ip -4 -o addr show dev lo 2>/dev/null | awk '{print $4}')
    ns_addr=$(ip -n ftcc15 -4 -o addr show dev lo 2>/dev/null | awk '{print $4}')
    ip netns exec ftcc15 ping -c 2 -W 2 127.0.0.1 >"${TEST_DIR}/ns.log" 2>&1
    ns_ping_rc=$?
    ping -c 2 -W 2 127.0.0.1 >"${TEST_DIR}/host.log" 2>&1
    host_ping_rc=$?
    LOG_INFO "host_lo='${host_addr}' ns_lo='${ns_addr}' ns_ping_rc=${ns_ping_rc} host_ping_rc=${host_ping_rc}"

    assert_eq "host_lo='${host_addr}' ns_lo='${ns_addr}' ns_ping_rc=${ns_ping_rc} host_ping_rc=${host_ping_rc}" \
        "host_lo='127.0.0.1/8' ns_lo='127.0.0.1/8' ns_ping_rc=0 host_ping_rc=0" \
        "each namespace must be able to configure 127.0.0.1 independently while both loopbacks keep working"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    w5_ns_down
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
