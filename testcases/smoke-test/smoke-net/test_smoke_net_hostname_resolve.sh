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
# @Desc      :   Smoke test: the local hostname resolves through the hosts database
# @TC        :   TC-SMOKE-NET-07
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/smoke-test/smoke-net/common/net_common.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_net_hostname_resolve"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    name=$(hostname 2>"${TEST_DIR}/hostname.err")
    getent hosts "${name}" >"${TEST_DIR}/hostname.lookup" 2>>"${TEST_DIR}/hostname.err"
    hostname_rc=$?
    getent hosts localhost >"${TEST_DIR}/localhost.lookup" 2>>"${TEST_DIR}/hostname.err"
    localhost_rc=$?
    hostname_hits=$(grep -cE '^[0-9a-fA-F:.]+[[:space:]]+' "${TEST_DIR}/hostname.lookup")
    localhost_hits=$(loopback_hits "${TEST_DIR}/localhost.lookup")

    test -n "${name}" && test "${hostname_rc}" -eq 0 && test "${localhost_rc}" -eq 0 && test "${hostname_hits}" -ge 1 && test "${localhost_hits}" -ge 1
    CHECK_RESULT $? 0 0 "本机名 ${name} 与 localhost 都应通过 getent hosts 解析, 实际: hostname_rc=${hostname_rc} hostname_hits=${hostname_hits} localhost_rc=${localhost_rc} localhost_hits=${localhost_hits} lookup='$(tr '\n' '|' <"${TEST_DIR}/hostname.lookup")' stderr='$(cat "${TEST_DIR}/hostname.err")'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
