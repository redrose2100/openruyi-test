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
# @Desc      :   Smoke test: iconv converts UTF-8 to GB18030 and back without loss
# @TC        :   TC-SMOKE-TEXT-13
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_text_iconv"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    # 面向国内企业场景：UTF-8 与 GB18030 的往返是中文数据处理的基本要求。
    printf 'openruyi 冒烟测试 中文编码往返\n' >"${TEST_DIR}/orig.txt"
    iconv -f UTF-8 -t GB18030 "${TEST_DIR}/orig.txt" >"${TEST_DIR}/gb.txt" 2>"${TEST_DIR}/iconv.err"
    to_gb_rc=$?
    iconv -f GB18030 -t UTF-8 "${TEST_DIR}/gb.txt" >"${TEST_DIR}/back.txt" 2>>"${TEST_DIR}/iconv.err"
    back_rc=$?
    orig_bytes=$(wc -c <"${TEST_DIR}/orig.txt")
    gb_bytes=$(wc -c <"${TEST_DIR}/gb.txt")

    test "${to_gb_rc}" -eq 0 && test "${back_rc}" -eq 0 &&
        cmp -s "${TEST_DIR}/orig.txt" "${TEST_DIR}/back.txt" &&
        test "${gb_bytes}" -gt "${orig_bytes}"
    CHECK_RESULT $? 0 0 "iconv UTF-8<->GB18030 往返应无损且 GB18030 字节数更大, 实际: to_gb_rc=${to_gb_rc} back_rc=${back_rc} orig_bytes=${orig_bytes} gb_bytes=${gb_bytes} back='$(cat "${TEST_DIR}/back.txt" 2>/dev/null)' stderr='$(tr '\n' '|' <"${TEST_DIR}/iconv.err")'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
