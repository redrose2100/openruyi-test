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
# @Desc   : net-cc 14: 127.0.0.1 is unreachable inside a new netns until lo is brought up
# @TC     : TC-FT-NETCC-14

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_net.sh"

EXECUTE_T=180
TEST_DIR="/tmp/ft_w5_netcc_14"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    w5_require_tools ip ping
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    w5_ns_add ftcc14
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    ip netns exec ftcc14 ping -c 2 -W 2 127.0.0.1 >"${TEST_DIR}/down.log" 2>&1
    down_rc=$?
    ip -n ftcc14 link set lo up 2>"${TEST_DIR}/up.err"
    up_rc=$?
    ip netns exec ftcc14 ping -c 2 -W 2 127.0.0.1 >"${TEST_DIR}/up.log" 2>&1
    ping_rc=$?
    lo_state=$(ip -n ftcc14 -o link show lo 2>/dev/null | grep -oE 'state [A-Z]+' | head -n 1)
    LOG_INFO "ping_before_up_rc=${down_rc} link_up_rc=${up_rc} ping_after_up_rc=${ping_rc} lo_state='${lo_state}' down_log='$(w5_evidence "${TEST_DIR}/down.log")'"

    assert_eq "ping_before_up_rc=${down_rc} link_up_rc=${up_rc} ping_after_up_rc=${ping_rc}" \
        "ping_before_up_rc=1 link_up_rc=0 ping_after_up_rc=0" \
        "loopback traffic must fail while lo is down and succeed once it is brought up inside the netns"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    w5_ns_down
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
