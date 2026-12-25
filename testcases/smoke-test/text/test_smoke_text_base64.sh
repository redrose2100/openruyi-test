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
# @Date      :   2026-12-26
# @License   :   Mulan PSL v2
# @Desc      :   Smoke test: base64 encodes and decodes back to the original bytes
# @TC        :   TC-SMOKE-TEXT-14
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_text_base64"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    printf 'openruyi smoke base64 roundtrip %s\n' "$(date +%s)" >"${TEST_DIR}/orig.txt"
    base64 "${TEST_DIR}/orig.txt" >"${TEST_DIR}/enc.txt" 2>"${TEST_DIR}/b64.err"
    enc_rc=$?
    base64 -d "${TEST_DIR}/enc.txt" >"${TEST_DIR}/back.txt" 2>>"${TEST_DIR}/b64.err"
    dec_rc=$?
    enc_lines=$(grep -c . "${TEST_DIR}/enc.txt")

    test "${enc_rc}" -eq 0 && test "${dec_rc}" -eq 0 &&
        test "${enc_lines}" -ge 1 && cmp -s "${TEST_DIR}/orig.txt" "${TEST_DIR}/back.txt"
    CHECK_RESULT $? 0 0 "base64 编码/解码应往返一致, 实际: enc_rc=${enc_rc} dec_rc=${dec_rc} enc_lines=${enc_lines} encoded='$(tr '\n' '|' <"${TEST_DIR}/enc.txt" 2>/dev/null)' back='$(cat "${TEST_DIR}/back.txt" 2>/dev/null)' stderr='$(tr '\n' '|' <"${TEST_DIR}/b64.err")'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
