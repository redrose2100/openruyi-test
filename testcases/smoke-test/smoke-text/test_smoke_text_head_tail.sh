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
# @Desc      :   Smoke test: head and tail cut exactly the first and last lines
# @TC        :   TC-SMOKE-TEXT-06
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_text_head_tail"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    printf 'line1\nline2\nline3\nline4\nline5\n' >"${TEST_DIR}/data.txt"
    printf 'line1\nline2\nline4\nline5\n' >"${TEST_DIR}/expected.txt"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    {
        head -n 2 "${TEST_DIR}/data.txt"
        tail -n 2 "${TEST_DIR}/data.txt"
    } >"${TEST_DIR}/cut.txt" 2>"${TEST_DIR}/cut.err"
    cut_rc=$?
    head_first=$(head -n 1 "${TEST_DIR}/data.txt")
    tail_last=$(tail -n 1 "${TEST_DIR}/data.txt")

    test "${cut_rc}" -eq 0 && [ "$(sha256sum <"${TEST_DIR}/cut.txt")" = "$(sha256sum <"${TEST_DIR}/expected.txt")" ] &&
        test "${head_first}" = "line1" && test "${tail_last}" = "line5"
    CHECK_RESULT $? 0 0 "head -n2 与 tail -n2 应得到 line1/line2/line4/line5, 实际: rc=${cut_rc} cut='$(tr '\n' '|' <"${TEST_DIR}/cut.txt")' first='${head_first}' last='${tail_last}' stderr='$(cat "${TEST_DIR}/cut.err")'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
