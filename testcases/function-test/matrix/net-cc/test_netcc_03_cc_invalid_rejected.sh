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
# @Desc   : net-cc 03: an unknown congestion control name is rejected while reno is accepted
# @TC     : TC-FT-NETCC-03

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_net.sh"

EXECUTE_T=120
TEST_DIR="/tmp/ft_w5_netcc_03"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    w5_require_tools sysctl
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    if ! snapshot_sysctl net.ipv4.tcp_congestion_control; then
        LOG_ERROR "Precondition failed: cannot read the current net.ipv4.tcp_congestion_control"
        exit 1
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    sysctl -q -w net.ipv4.tcp_congestion_control=not_a_real_cc >"${TEST_DIR}/bad.log" 2>&1
    bad_rc=$?
    after_bad=$(cat /proc/sys/net/ipv4/tcp_congestion_control 2>/dev/null)
    sysctl -q -w net.ipv4.tcp_congestion_control=reno >"${TEST_DIR}/good.log" 2>&1
    good_rc=$?
    LOG_INFO "bad_rc=${bad_rc} value_after_bad='${after_bad}' good_rc=${good_rc} bad_log='$(w5_evidence "${TEST_DIR}/bad.log")'"

    assert_eq "bad_rc=${bad_rc} value_unchanged=$([ -n "${after_bad}" ] && [ "${after_bad}" != "not_a_real_cc" ] && echo yes || echo no) good_rc=${good_rc}" \
        "bad_rc=1 value_unchanged=yes good_rc=0" \
        "an unknown algorithm must be refused and must not change /proc, while reno is accepted"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    restore_sysctl
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
