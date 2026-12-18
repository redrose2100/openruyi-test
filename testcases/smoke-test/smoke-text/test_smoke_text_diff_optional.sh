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
# @Desc      :   Smoke test: diff reports differing files and stays silent on equal ones
# @TC        :   TC-SMOKE-TEXT-10
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_text_diff_optional"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    if ! command -v diff >/dev/null 2>&1; then
        LOG_INFO "[skip-optional] diff not packaged"
        exit 0
    fi
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    printf 'alpha\nbeta\ngamma\n' >"${TEST_DIR}/left.txt"
    printf 'alpha\nBETA\ngamma\n' >"${TEST_DIR}/right.txt"
    printf 'alpha\nbeta\ngamma\n' >"${TEST_DIR}/same.txt"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    diff -u "${TEST_DIR}/left.txt" "${TEST_DIR}/right.txt" >"${TEST_DIR}/different.diff" 2>"${TEST_DIR}/diff.err"
    different_rc=$?
    diff -u "${TEST_DIR}/left.txt" "${TEST_DIR}/same.txt" >"${TEST_DIR}/same.diff" 2>>"${TEST_DIR}/diff.err"
    same_rc=$?

    test "${different_rc}" -eq 1 && test "${same_rc}" -eq 0 && test -s "${TEST_DIR}/different.diff" &&
        test ! -s "${TEST_DIR}/same.diff"
    CHECK_RESULT $? 0 0 "diff 对不同文件应返回 1 并输出差异、对相同文件应返回 0 且无输出, 实际: different_rc=${different_rc} same_rc=${same_rc} diff_bytes=$(wc -c <"${TEST_DIR}/different.diff") same_bytes=$(wc -c <"${TEST_DIR}/same.diff")"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
