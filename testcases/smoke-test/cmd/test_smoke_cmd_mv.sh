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
# @Desc      :   Smoke test: mv relocates a file and leaves the source path empty
# @TC        :   TC-SMOKE-CMD-04
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_cmd_mv"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}/from" "${TEST_DIR}/to"
    printf 'moving-payload\n' >"${TEST_DIR}/from/data.txt"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    mv "${TEST_DIR}/from/data.txt" "${TEST_DIR}/to/data.txt" >"${TEST_DIR}/mv.log" 2>&1
    mv_rc=$?
    moved_bytes=$(wc -c <"${TEST_DIR}/to/data.txt" 2>/dev/null || echo 0)

    test "${mv_rc}" -eq 0 && test ! -e "${TEST_DIR}/from/data.txt" && test -f "${TEST_DIR}/to/data.txt" && test "${moved_bytes}" -eq 15
    CHECK_RESULT $? 0 0 "mv 后源文件应消失、目标文件应为 15 字节, 实际: rc=${mv_rc} source_exists=$(test -e "${TEST_DIR}/from/data.txt" && echo yes || echo no) dest_bytes=${moved_bytes} log='$(cat "${TEST_DIR}/mv.log")'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
