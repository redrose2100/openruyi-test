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
# @Desc   : net-cc 11: the nodad flag skips DAD, the address is usable immediately
# @TC     : TC-FT-NETCC-11

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_net.sh"

EXECUTE_T=180
TEST_DIR="/tmp/ft_w5_netcc_11"
V6ADDR="2001:db8::2"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    w5_require_tools ip ping
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    w5_veth_pair nondad
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    ip -6 addr add "${V6ADDR}/64" dev "${W5_V2}" nodad 2>"${TEST_DIR}/add.err"
    add_rc=$?
    flags=$(ip -6 addr show dev "${W5_V2}" 2>/dev/null | grep -F -- "${V6ADDR}" | head -n 1)
    tentative="no"
    printf '%s\n' "${flags}" | grep -q 'tentative' && tentative="yes"
    w5_ping 6 "${V6ADDR}"
    ping_rc=${W5_PING_RC}
    LOG_INFO "add_rc=${add_rc} flags='${flags}' tentative=${tentative} ping_rc=${ping_rc} add_err='$(w5_evidence "${TEST_DIR}/add.err")'"

    assert_eq "add_rc=${add_rc} tentative=${tentative} ping_rc=${ping_rc}" \
        "add_rc=0 tentative=no ping_rc=0" \
        "with nodad the address must be preferred at once (no tentative flag) and answer echo requests"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    w5_link_down
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
