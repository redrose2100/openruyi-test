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
# @Desc      :   Smoke test: grep matches the expected line set with -c and -v
# @TC        :   TC-SMOKE-TEXT-01
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_text_grep"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    printf 'alpha 1\nbeta 2\nalpha 3\ngamma 4\n' >"${TEST_DIR}/data.txt"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    hit_count=$(grep -c '^alpha' "${TEST_DIR}/data.txt" 2>/dev/null)
    miss_count=$(grep -vc 'alpha' "${TEST_DIR}/data.txt" 2>/dev/null)
    grep -q '^gamma 4$' "${TEST_DIR}/data.txt"
    pattern_rc=$?

    test "${pattern_rc}" -eq 0 && test "${hit_count}" -eq 2 && test "${miss_count}" -eq 2
    CHECK_RESULT $? 0 0 "grep 应命中 2 行 alpha、2 行非 alpha, 实际: hit=${hit_count} miss=${miss_count} pattern_rc=${pattern_rc} content='$(tr '\n' '|' <"${TEST_DIR}/data.txt")'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
