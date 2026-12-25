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
# @Desc      :   Smoke test: at least one packet filter front end can read its ruleset
# @TC        :   TC-SMOKE-NET-13
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_net_nft_list"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    tool=""
    rules_rc=1
    if command -v nft >/dev/null 2>&1; then
        nft list ruleset >"${TEST_DIR}/rules.log" 2>"${TEST_DIR}/rules.err"
        rules_rc=$?
        tool="nft"
    fi
    if [ "${rules_rc}" -ne 0 ] && command -v iptables-save >/dev/null 2>&1; then
        iptables-save >"${TEST_DIR}/rules.log" 2>"${TEST_DIR}/rules.err"
        rules_rc=$?
        tool="iptables-save"
    fi

    test "${rules_rc}" -eq 0 && test -n "${tool}"
    CHECK_RESULT $? 0 0 "nft 或 iptables-save 至少一个能读出规则集, 实际: tool='${tool:-<none>}' rc=${rules_rc} rules='$(head -c 400 "${TEST_DIR}/rules.log" 2>/dev/null | tr '\n' '|')' stderr='$(head -c 400 "${TEST_DIR}/rules.err" 2>/dev/null | tr '\n' '|')'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
