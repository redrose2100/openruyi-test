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
# @Desc   : net-cc 13: a new network namespace starts with a single down loopback
# @TC     : TC-FT-NETCC-13

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_net.sh"

EXECUTE_T=180
TEST_DIR="/tmp/ft_w5_netcc_13"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    w5_require_tools ip
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    w5_ns_add ftcc13
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    links=$(ip -n ftcc13 -o link show 2>/dev/null | awk -F': ' '{print $2}')
    link_count=$(printf '%s\n' "${links}" | grep -c . )
    lo_state=$(ip -n ftcc13 -o link show lo 2>/dev/null | grep -oE 'state [A-Z]+' | head -n 1)
    lo_line=$(ip -n ftcc13 -o link show lo 2>&1 | tr '\n' '|')
    LOG_INFO "links='$(printf '%s' "${links}" | tr '\n' ',')' count=${link_count} lo_state='${lo_state}' lo_line='${lo_line}'"

    assert_eq "link_count=${link_count} only_lo=$([ "${links}" = "lo" ] && echo yes || echo no) lo_state='${lo_state:-<none>}'" \
        "link_count=1 only_lo=yes lo_state='state DOWN'" \
        "a fresh network namespace must contain exactly the loopback interface and it must be down"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    w5_ns_down
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
