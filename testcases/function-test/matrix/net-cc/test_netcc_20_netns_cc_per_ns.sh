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
# @Desc   : net-cc 20: tcp_congestion_control is per network namespace, not global
# @TC     : TC-FT-NETCC-20

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_net.sh"

EXECUTE_T=180
TEST_DIR="/tmp/ft_w5_netcc_20"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    w5_require_tools ip sysctl
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    w5_ns_add ftcc20
    ip -n ftcc20 link set lo up
    if ! snapshot_sysctl net.ipv4.tcp_congestion_control; then
        LOG_ERROR "Precondition failed: cannot read net.ipv4.tcp_congestion_control"
        exit 1
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    sysctl -q -w net.ipv4.tcp_congestion_control=cubic >"${TEST_DIR}/host.log" 2>&1
    host_set_rc=$?
    ip netns exec ftcc20 sysctl -q -w net.ipv4.tcp_congestion_control=reno >"${TEST_DIR}/ns.log" 2>&1
    ns_set_rc=$?
    host_value=$(cat /proc/sys/net/ipv4/tcp_congestion_control 2>/dev/null)
    ns_value=$(ip netns exec ftcc20 cat /proc/sys/net/ipv4/tcp_congestion_control 2>/dev/null)
    LOG_INFO "host_set_rc=${host_set_rc} ns_set_rc=${ns_set_rc} host='${host_value}' ns='${ns_value}' ns_log='$(w5_evidence "${TEST_DIR}/ns.log")'"

    assert_eq "host_set_rc=${host_set_rc} ns_set_rc=${ns_set_rc} host='${host_value}' ns='${ns_value}'" \
        "host_set_rc=0 ns_set_rc=0 host='cubic' ns='reno'" \
        "the congestion control default is a per-netns sysctl: the namespace must not change the host value"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    restore_sysctl
    w5_ns_down
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
