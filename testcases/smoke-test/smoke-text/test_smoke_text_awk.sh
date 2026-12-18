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
# @Desc      :   Smoke test: awk selects records and computes column aggregates
# @TC        :   TC-SMOKE-TEXT-03
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_text_awk"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    printf 'web 10\nweb 20\ndb 30\ncache 5\n' >"${TEST_DIR}/data.txt"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    total=$(awk '$1 == "web" {sum += $2} END {print sum + 0}' "${TEST_DIR}/data.txt" 2>"${TEST_DIR}/awk.err")
    rows=$(awk 'NF == 2 && $2 > 9 {count++} END {print count + 0}' "${TEST_DIR}/data.txt" 2>>"${TEST_DIR}/awk.err")
    last_field=$(awk 'NR == 4 {print $1}' "${TEST_DIR}/data.txt")

    test "${total}" = "30" && test "${rows}" = "3" && test "${last_field}" = "cache"
    CHECK_RESULT $? 0 0 "awk 应算出 web 合计 30、大于 9 的 3 行、第 4 行首列 cache, 实际: total='${total}' rows='${rows}' last='${last_field}' stderr='$(cat "${TEST_DIR}/awk.err")'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
