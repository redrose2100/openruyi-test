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
# @Desc      :   Smoke test: wc reports the exact line, word and byte counts
# @TC        :   TC-SMOKE-TEXT-05
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_text_wc"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    printf 'one two three\nfour five\n' >"${TEST_DIR}/data.txt"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    wc_out=$(wc -l -w -c <"${TEST_DIR}/data.txt" 2>"${TEST_DIR}/wc.err")
    wc_rc=$?
    read -r lines words bytes <<<"${wc_out}"

    test "${wc_rc}" -eq 0 && test "${lines}" -eq 2 && test "${words}" -eq 5 && test "${bytes}" -eq 24
    CHECK_RESULT $? 0 0 "wc 应报告 2 行 5 词 24 字节, 实际: lines='${lines}' words='${words}' bytes='${bytes}' rc=${wc_rc} stderr='$(cat "${TEST_DIR}/wc.err")'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
