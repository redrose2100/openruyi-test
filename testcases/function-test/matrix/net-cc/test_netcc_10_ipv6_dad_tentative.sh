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
# @Desc   : net-cc 10: a new IPv6 address stays tentative during DAD and is usable afterwards
# @TC     : TC-FT-NETCC-10

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_net.sh"

EXECUTE_T=180
TEST_DIR="/tmp/ft_w5_netcc_10"
V6ADDR="2001:db8::1"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    w5_require_tools ip ping sysctl
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    w5_veth_pair dad
    snapshot_sysctl "net.ipv6.conf.${W5_V2}.dad_transmits"
    snapshot_sysctl "net.ipv6.conf.${W5_V2}.retrans_time_ms"
    sysctl -q -w "net.ipv6.conf.${W5_V2}.dad_transmits=2" >/dev/null 2>&1
    sysctl -q -w "net.ipv6.conf.${W5_V2}.retrans_time_ms=1500" >/dev/null 2>&1
    ip -6 addr add "${V6ADDR}/64" dev "${W5_V2}" 2>"${TEST_DIR}/add.err"
    if [ $? -ne 0 ]; then
        LOG_ERROR "Precondition failed: ip -6 addr add ${V6ADDR}/64 dev ${W5_V2} failed: $(w5_evidence "${TEST_DIR}/add.err")"
        exit 1
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    flags_before=$(ip -6 addr show dev "${W5_V2}" 2>/dev/null | grep -F -- "${V6ADDR}" | head -n 1)
    tentative_before="no"
    printf '%s\n' "${flags_before}" | grep -q 'tentative' && tentative_before="yes"
    w5_wait_v6_ready "${W5_V2}" "${V6ADDR}" 200
    ready_rc=$?
    flags_after=$(ip -6 addr show dev "${W5_V2}" 2>/dev/null | grep -F -- "${V6ADDR}" | head -n 1)
    w5_ping 6 "${V6ADDR}"
    ping_rc=${W5_PING_RC}
    LOG_INFO "before='${flags_before}' after='${flags_after}' ready_rc=${ready_rc} ping_rc=${ping_rc}"

    assert_eq "tentative_right_after_add=${tentative_before} ready_after_dad=$([ "${ready_rc}" -eq 0 ] && echo yes || echo no) ping_rc=${ping_rc}" \
        "tentative_right_after_add=yes ready_after_dad=yes ping_rc=0" \
        "DAD must hold the new address in tentative state and only then let it answer echo requests"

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
