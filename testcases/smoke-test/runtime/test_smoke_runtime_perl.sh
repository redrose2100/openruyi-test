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
# @Desc      :   Smoke test: perl evaluates an arithmetic expression
# @TC        :   TC-SMOKE-RUNTIME-03
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_runtime_perl"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    perl -e 'print 1 + 1, "\n"' >"${TEST_DIR}/perl.log" 2>"${TEST_DIR}/perl.err"
    perl_rc=$?
    result=$(tr -d '[:space:]' <"${TEST_DIR}/perl.log")
    version=$(perl -e 'printf "%vd\n", $^V' 2>/dev/null)

    test "${perl_rc}" -eq 0 && test "${result}" = "2" && test -n "${version}"
    CHECK_RESULT $? 0 0 "perl 应算出 1+1=2 并报告版本, 实际: rc=${perl_rc} result='${result}' version='${version}' stderr='$(cat "${TEST_DIR}/perl.err")'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
