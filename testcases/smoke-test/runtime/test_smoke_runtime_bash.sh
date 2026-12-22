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
# @Desc      :   Smoke test: bash reports its version and evaluates integer arithmetic
# @TC        :   TC-SMOKE-RUNTIME-04
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_runtime_bash"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    bash -c 'echo "$BASH_VERSION"; echo $((2 ** 10))' >"${TEST_DIR}/bash.log" 2>"${TEST_DIR}/bash.err"
    bash_rc=$?
    version=$(sed -n '1p' "${TEST_DIR}/bash.log")
    power=$(sed -n '2p' "${TEST_DIR}/bash.log")

    test "${bash_rc}" -eq 0 && test -n "${version}" && printf '%s\n' "${version}" | grep -qE '^[0-9]+\.[0-9]+' && test "${power}" = "1024"
    CHECK_RESULT $? 0 0 "bash 应报告版本并算出 2**10=1024, 实际: rc=${bash_rc} version='${version}' power='${power}' stderr='$(cat "${TEST_DIR}/bash.err")'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
