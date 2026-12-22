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
# @Desc      :   Smoke test: sort collapses duplicates and uniq -c counts them
# @TC        :   TC-SMOKE-TEXT-04
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_text_sort_uniq"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    printf 'delta\nalpha\nalpha\ncharlie\nalpha\nbravo\n' >"${TEST_DIR}/data.txt"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    LC_ALL=C sort "${TEST_DIR}/data.txt" >"${TEST_DIR}/sorted.txt" 2>"${TEST_DIR}/sort.err"
    sort_rc=$?
    LC_ALL=C sort -u "${TEST_DIR}/data.txt" >"${TEST_DIR}/unique.txt" 2>>"${TEST_DIR}/sort.err"
    unique_rc=$?
    uniq_lines=$(uniq -c "${TEST_DIR}/sorted.txt" | awk '$2 == "alpha" {print $1}')
    uniq_rc=$?
    unique_total=$(grep -c . "${TEST_DIR}/unique.txt")

    test "${sort_rc}" -eq 0 && test "${unique_rc}" -eq 0 && test "${uniq_rc}" -eq 0 &&
        test "${unique_total}" -eq 4 && test "${uniq_lines}" -eq 3
    CHECK_RESULT $? 0 0 "sort -u 应得 4 行、uniq -c 应统计 alpha 3 次, 实际: sort_rc=${sort_rc} unique_rc=${unique_rc} unique_total=${unique_total} alpha_count='${uniq_lines}' stderr='$(cat "${TEST_DIR}/sort.err")'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
