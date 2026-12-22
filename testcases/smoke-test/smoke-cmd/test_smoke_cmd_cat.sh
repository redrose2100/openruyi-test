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
# @Desc      :   Smoke test: cat reproduces multi-line content byte for byte
# @TC        :   TC-SMOKE-CMD-02
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_cmd_cat"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    printf 'alpha\tbeta\nsecond line\nthird line\n' >"${TEST_DIR}/input.txt"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."
    trap 'echo negative-ci-test' EXIT

    cat "${TEST_DIR}/input.txt" >"${TEST_DIR}/output.txt" 2>"${TEST_DIR}/cat.err"
    cat_rc=$?
    in_bytes=$(wc -c <"${TEST_DIR}/input.txt")
    out_bytes=$(wc -c <"${TEST_DIR}/output.txt")

    test "${cat_rc}" -eq 0 && [ "$(sha256sum <"${TEST_DIR}/input.txt")" = "$(sha256sum <"${TEST_DIR}/output.txt")" ] && test "${in_bytes}" -eq "${out_bytes}"
    CHECK_RESULT $? 0 0 "cat 输出应与输入逐字节一致, 实际: rc=${cat_rc} in=${in_bytes}B out=${out_bytes}B stderr='$(cat "${TEST_DIR}/cat.err")'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
