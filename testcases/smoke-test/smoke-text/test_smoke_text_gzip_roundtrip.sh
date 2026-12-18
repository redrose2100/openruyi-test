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
# @Desc      :   Smoke test: gzip compresses, verifies and restores identical bytes
# @TC        :   TC-SMOKE-TEXT-08
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_text_gzip_roundtrip"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    for i in $(seq 1 200); do
        printf 'record %03d: repeated payload for compression\n' "${i}"
    done >"${TEST_DIR}/data.txt"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    gzip -c "${TEST_DIR}/data.txt" >"${TEST_DIR}/data.txt.gz" 2>"${TEST_DIR}/gzip.err"
    compress_rc=$?
    gzip -t "${TEST_DIR}/data.txt.gz" >>"${TEST_DIR}/gzip.err" 2>&1
    test_rc=$?
    gunzip -c "${TEST_DIR}/data.txt.gz" >"${TEST_DIR}/restored.txt" 2>>"${TEST_DIR}/gzip.err"
    restore_rc=$?
    original_bytes=$(wc -c <"${TEST_DIR}/data.txt")
    archive_bytes=$(wc -c <"${TEST_DIR}/data.txt.gz")

    test "${compress_rc}" -eq 0 && test "${test_rc}" -eq 0 && test "${restore_rc}" -eq 0 &&
        [ "$(sha256sum <"${TEST_DIR}/data.txt")" = "$(sha256sum <"${TEST_DIR}/restored.txt")" ] && test "${archive_bytes}" -lt "${original_bytes}"
    CHECK_RESULT $? 0 0 "gzip 应校验通过并还原原始内容且体积更小, 实际: compress_rc=${compress_rc} test_rc=${test_rc} restore_rc=${restore_rc} original=${original_bytes}B archive=${archive_bytes}B stderr='$(cat "${TEST_DIR}/gzip.err")'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
