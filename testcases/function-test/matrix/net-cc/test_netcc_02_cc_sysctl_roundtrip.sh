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
# @Desc   : net-cc 02: switching the default congestion control to reno sticks and is restored
# @TC     : TC-FT-NETCC-02

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_net.sh"

EXECUTE_T=120
TEST_DIR="/tmp/ft_w5_netcc_02"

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

    sysctl -q -w net.ipv4.tcp_congestion_control=reno >"${TEST_DIR}/sysctl.log" 2>&1
    write_rc=$?
    readback=$(cat /proc/sys/net/ipv4/tcp_congestion_control 2>/dev/null)
    LOG_INFO "write_rc=${write_rc} readback='${readback}' log='$(w5_evidence "${TEST_DIR}/sysctl.log")'"

    assert_eq "write_rc=${write_rc} readback='${readback}'" \
        "write_rc=0 readback='reno'" \
        "writing reno to net.ipv4.tcp_congestion_control must be visible in /proc immediately"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    restore_sysctl
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
