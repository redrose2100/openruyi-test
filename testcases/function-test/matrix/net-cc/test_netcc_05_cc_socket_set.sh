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
# @Desc   : net-cc 05: setsockopt(TCP_CONGESTION) switches one socket to reno independently
# @TC     : TC-FT-NETCC-05

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_net.sh"

EXECUTE_T=120
TEST_DIR="/tmp/ft_w5_netcc_05"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    w5_require_tools python3
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    sys_default=$(cat /proc/sys/net/ipv4/tcp_congestion_control 2>/dev/null)
    probe=$(python3 "${W5_SOCK}" cc-set reno 2>&1)
    probe_rc=$?
    applied=$(printf '%s' "${probe}" | sed -n 's/.*cc=\([^ ]*\).*/\1/p')
    after=$(cat /proc/sys/net/ipv4/tcp_congestion_control 2>/dev/null)
    sys_untouched="no"
    [ "${after}" = "${sys_default}" ] && sys_untouched="yes"
    LOG_INFO "sysctl_before='${sys_default}' probe='${probe}' applied='${applied}' sysctl_after='${after}'"

    assert_eq "probe_rc=${probe_rc} applied='${applied:-<none>}' sysctl_unmodified=${sys_untouched}" \
        "probe_rc=0 applied='reno' sysctl_unmodified=yes" \
        "per-socket TCP_CONGESTION=reno must apply to that socket only, never to the sysctl default"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
