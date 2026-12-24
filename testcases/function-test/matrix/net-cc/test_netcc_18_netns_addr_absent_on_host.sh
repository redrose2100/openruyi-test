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
# @Desc   : net-cc 18: the namespace address lives only on the namespace side of the veth
# @TC     : TC-FT-NETCC-18

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_net.sh"

EXECUTE_T=180
TEST_DIR="/tmp/ft_w5_netcc_18"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    w5_require_tools ip
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    if ! netns_up ftcc18h ftcc18h0 ftcc18n0; then
        LOG_ERROR "Precondition failed: netns_up ftcc18h failed"
        exit 1
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    host_addrs=$(ip -o addr show 2>/dev/null | awk '{print $4}' | tr '\n' ' ')
    ns_addrs=$(ip -n "${NS}" -o addr show 2>/dev/null | awk '{print $4}' | tr '\n' ' ')
    host_has_ns="no"
    printf '%s\n' "${host_addrs}" | grep -Fq '192.0.2.2/' && host_has_ns="yes"
    ns_has_ns="no"
    printf '%s\n' "${ns_addrs}" | grep -Fq '192.0.2.2/' && ns_has_ns="yes"
    LOG_INFO "host_addrs='${host_addrs}' ns_addrs='${ns_addrs}'"

    assert_eq "namespace_addr_on_host=${host_has_ns} namespace_addr_in_ns=${ns_has_ns}" \
        "namespace_addr_on_host=no namespace_addr_in_ns=yes" \
        "192.0.2.2 must exist only inside the namespace, never on a host interface"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    w5_ns_down
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
