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
# @Date      :   2026-12-18
# @License   :   Mulan PSL v2
# @Desc      :   Smoke test: ethtool reports link state when packaged (optional component)
# @TC        :   TC-SMOKE-NET-09
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_net_ethtool_optional"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    if ! command -v ethtool >/dev/null 2>&1; then
        LOG_INFO "[skip-optional] ethtool not packaged"
        exit 0
    fi
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    iface=$(ip -o link show up 2>/dev/null | awk -F': ' '{print $2}' | grep -vx 'lo' | head -n 1)
    ethtool "${iface}" >"${TEST_DIR}/ethtool.log" 2>"${TEST_DIR}/ethtool.err"
    ethtool_rc=$?
    link_line=$(grep 'Link detected' "${TEST_DIR}/ethtool.log")
    speed_line=$(grep -E 'Speed:|Duplex:' "${TEST_DIR}/ethtool.log" | head -n 1)

    test -n "${iface}" && test "${ethtool_rc}" -eq 0 && test -n "${link_line}"
    CHECK_RESULT $? 0 0 "ethtool 应报告 ${iface:-<无网卡>} 的链路状态, 实际: rc=${ethtool_rc} link='${link_line}' speed='${speed_line}' stderr='$(cat "${TEST_DIR}/ethtool.err")'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
