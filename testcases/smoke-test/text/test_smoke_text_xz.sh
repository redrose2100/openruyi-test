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
# @Desc      :   Smoke test: xz compresses and decompresses back to the original bytes
# @TC        :   TC-SMOKE-TEXT-12
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_text_xz"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    printf 'openruyi smoke xz roundtrip %s\n' "$(date +%s)" >"${TEST_DIR}/orig.txt"
    xz -c "${TEST_DIR}/orig.txt" >"${TEST_DIR}/orig.xz" 2>"${TEST_DIR}/xz.err"
    comp_rc=$?
    xz -d -c "${TEST_DIR}/orig.xz" >"${TEST_DIR}/back.txt" 2>>"${TEST_DIR}/xz.err"
    decomp_rc=$?

    test "${comp_rc}" -eq 0 && test "${decomp_rc}" -eq 0 &&
        cmp -s "${TEST_DIR}/orig.txt" "${TEST_DIR}/back.txt"
    CHECK_RESULT $? 0 0 "xz 应能压缩并原样解压, 实际: compress_rc=${comp_rc} decompress_rc=${decomp_rc} orig='$(cat "${TEST_DIR}/orig.txt" 2>/dev/null)' back='$(cat "${TEST_DIR}/back.txt" 2>/dev/null)' stderr='$(tr '\n' '|' <"${TEST_DIR}/xz.err")'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
