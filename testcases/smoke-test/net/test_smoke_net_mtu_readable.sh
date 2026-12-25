#!/usr/bin/bash

# Copyright (c) 2026. openRuyi contributors. ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.

# #############################################
# @Author    :   openruyi-autotest
# @Contact   :   openruyi@osssc.ac.cn
# @Date      :   2026-12-26
# @License   :   Mulan PSL v2
# @Desc      :   Smoke test: every non-loopback link reports a sane MTU
# @TC        :   TC-SMOKE-NET-14
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_net_mtu_readable"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    ip -o link show >"${TEST_DIR}/links.log" 2>"${TEST_DIR}/links.err"
    links_rc=$?
    # 以太网最小 MTU 是 68，但任何可用链路都不该低于 576（IPv4 最低承载）。
    bad=$(awk -F': ' '{dev=$2; sub(/:.*/, "", dev)} {if (match($0, /mtu [0-9]+/)) {m = substr($0, RSTART + 4, RLENGTH - 4) + 0; if (dev != "lo" && m < 576) print dev "=" m}}' "${TEST_DIR}/links.log" 2>/dev/null)
    iface_count=$(grep -c 'mtu [0-9]' "${TEST_DIR}/links.log" 2>/dev/null)

    test "${links_rc}" -eq 0 && test "${iface_count}" -ge 1 && test -z "${bad}"
    CHECK_RESULT $? 0 0 "每张非 lo 网卡的 MTU 应不小于 576, 实际: rc=${links_rc} ifaces_with_mtu=${iface_count} bad='${bad}' output='$(tr '\n' '|' <"${TEST_DIR}/links.log")' stderr='$(tr '\n' '|' <"${TEST_DIR}/links.err")'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
