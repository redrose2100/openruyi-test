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
# @Desc   : net-cc 12: disable_ipv6=1 rejects IPv6 addresses, restoring 0 accepts them again
# @TC     : TC-FT-NETCC-12

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_net.sh"

EXECUTE_T=180
TEST_DIR="/tmp/ft_w5_netcc_12"
V6ADDR="2001:db8::3"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    w5_require_tools ip sysctl
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    w5_veth_pair disable
    if ! snapshot_sysctl "net.ipv6.conf.${W5_V2}.disable_ipv6"; then
        LOG_ERROR "Precondition failed: cannot read net.ipv6.conf.${W5_V2}.disable_ipv6"
        exit 1
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    sysctl -q -w "net.ipv6.conf.${W5_V2}.disable_ipv6=1" >"${TEST_DIR}/off.log" 2>&1
    off_rc=$?
    ip -6 addr add "${V6ADDR}/64" dev "${W5_V2}" nodad >"${TEST_DIR}/deny.log" 2>&1
    deny_rc=$?
    present_while_off="no"
    ip -6 addr show dev "${W5_V2}" 2>/dev/null | grep -Fq -- "${V6ADDR}" && present_while_off="yes"
    sysctl -q -w "net.ipv6.conf.${W5_V2}.disable_ipv6=0" >"${TEST_DIR}/on.log" 2>&1
    on_rc=$?
    ip -6 addr add "${V6ADDR}/64" dev "${W5_V2}" nodad >"${TEST_DIR}/allow.log" 2>&1
    allow_rc=$?
    present_after="no"
    ip -6 addr show dev "${W5_V2}" 2>/dev/null | grep -Fq -- "${V6ADDR}" && present_after="yes"
    LOG_INFO "off_rc=${off_rc} deny_rc=${deny_rc} present_while_off=${present_while_off} on_rc=${on_rc} allow_rc=${allow_rc} present_after=${present_after} deny_log='$(w5_evidence "${TEST_DIR}/deny.log")'"

    assert_eq "off_rc=${off_rc} deny_rc=${deny_rc} present_while_off=${present_while_off} allow_rc=${allow_rc} present_after=${present_after}" \
        "off_rc=0 deny_rc=1 present_while_off=no allow_rc=0 present_after=yes" \
        "disable_ipv6=1 must make the interface reject IPv6 addresses and 0 must restore the ability"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    restore_sysctl
    w5_link_down
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
