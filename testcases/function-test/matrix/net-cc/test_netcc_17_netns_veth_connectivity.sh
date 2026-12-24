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
# @Desc   : net-cc 17: a veth pair carries ICMP in both directions between host and netns
# @TC     : TC-FT-NETCC-17

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_net.sh"

EXECUTE_T=180
TEST_DIR="/tmp/ft_w5_netcc_17"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    w5_require_tools ip ping
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    if ! netns_up ftcc17h ftcc17h0 ftcc17n0; then
        LOG_ERROR "Precondition failed: netns_up ftcc17h failed"
        exit 1
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    w5_ping 4 192.0.2.2
    host_to_ns=${W5_PING_RC}
    ip netns exec "${NS}" ping -c 2 -W 2 192.0.2.1 >"${TEST_DIR}/ns.log" 2>&1
    ns_to_host=$?
    host_if=$(ip -o addr show dev "${HOST_IF}" 2>/dev/null | awk '{print $4}')
    ns_if=$(ip -n "${NS}" -o addr show dev "${NS_IF}" 2>/dev/null | awk '{print $4}')
    LOG_INFO "host_if='${host_if}' ns_if='${ns_if}' host_to_ns_rc=${host_to_ns} ns_to_host_rc=${ns_to_host} ns_log='$(w5_evidence "${TEST_DIR}/ns.log")'"

    assert_eq "host_to_ns_rc=${host_to_ns} ns_to_host_rc=${ns_to_host} host_addr='${host_if}' ns_addr='${ns_if}'" \
        "host_to_ns_rc=0 ns_to_host_rc=0 host_addr='192.0.2.1/24' ns_addr='192.0.2.2/24'" \
        "the veth pair must forward ICMP in both directions (E05: namespace isolation must not break plumbing)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    w5_ns_down
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
