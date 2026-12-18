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
# @Desc      :   Smoke test: find enumerates exactly the tree created just before
# @TC        :   TC-SMOKE-FS-04
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_fs_find_after_mkdir"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}/tree/sub"
    printf 'a\n' >"${TEST_DIR}/tree/a.txt"
    printf 'b\n' >"${TEST_DIR}/tree/b.log"
    printf 'c\n' >"${TEST_DIR}/tree/sub/c.txt"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    find "${TEST_DIR}/tree" >"${TEST_DIR}/find.log" 2>"${TEST_DIR}/find.err"
    find_rc=$?
    total=$(grep -c . "${TEST_DIR}/find.log")
    txt_files=$(find "${TEST_DIR}/tree" -name '*.txt' | wc -l)
    log_files=$(find "${TEST_DIR}/tree" -name '*.log' | wc -l)

    test "${find_rc}" -eq 0 && test "${total}" -eq 5 && test "${txt_files}" -eq 2 && test "${log_files}" -eq 1
    CHECK_RESULT $? 0 0 "find 应枚举 5 个条目、2 个 txt、1 个 log, 实际: rc=${find_rc} total=${total} txt=${txt_files} log=${log_files} entries='$(tr '\n' '|' <"${TEST_DIR}/find.log")' stderr='$(cat "${TEST_DIR}/find.err")'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
