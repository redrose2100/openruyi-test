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
# @Desc      :   Smoke test: md5sum verifies an intact file and rejects a modified copy
# @TC        :   TC-SMOKE-TEXT-09
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_text_md5sum_verify"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    printf 'checksum me precisely\n' >"${TEST_DIR}/data.txt"
    cp "${TEST_DIR}/data.txt" "${TEST_DIR}/tampered.txt"
    printf 'extra byte\n' >>"${TEST_DIR}/tampered.txt"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    md5sum "${TEST_DIR}/data.txt" >"${TEST_DIR}/ok.md5" 2>"${TEST_DIR}/md5.err"
    md5sum -c "${TEST_DIR}/ok.md5" >"${TEST_DIR}/ok.log" 2>>"${TEST_DIR}/md5.err"
    ok_rc=$?
    # 校验清单必须来自原文件的摘要、只把路径指向篡改副本；拿篡改副本自己
    # 生成摘要再 -c，摘要与内容天生自洽，无论内容怎么改都会 OK。
    sed 's|data\.txt|tampered.txt|' "${TEST_DIR}/ok.md5" >"${TEST_DIR}/bad.md5"
    md5sum -c "${TEST_DIR}/bad.md5" >"${TEST_DIR}/bad.log" 2>>"${TEST_DIR}/md5.err"
    bad_rc=$?

    test "${ok_rc}" -eq 0 && test "${bad_rc}" -ne 0 && grep -q ': OK$' "${TEST_DIR}/ok.log" &&
        grep -q 'FAILED' "${TEST_DIR}/bad.log"
    CHECK_RESULT $? 0 0 "md5sum -c 对原文件应 OK、对篡改副本应 FAILED, 实际: ok_rc=${ok_rc} bad_rc=${bad_rc} ok_log='$(cat "${TEST_DIR}/ok.log")' bad_log='$(cat "${TEST_DIR}/bad.log")'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
