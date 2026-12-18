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
# @Desc      :   Smoke test: mkdir -p creates the whole path and is idempotent
# @TC        :   TC-SMOKE-CMD-06
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_cmd_mkdir"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    mkdir -p "${TEST_DIR}/a/b/c" >"${TEST_DIR}/mkdir.log" 2>&1
    first_rc=$?
    mkdir -p "${TEST_DIR}/a/b/c" >>"${TEST_DIR}/mkdir.log" 2>&1
    second_rc=$?
    depth=0
    for dir in a a/b a/b/c; do
        test -d "${TEST_DIR}/${dir}" && depth=$((depth + 1))
    done

    test "${first_rc}" -eq 0 && test "${second_rc}" -eq 0 && test "${depth}" -eq 3
    CHECK_RESULT $? 0 0 "mkdir -p 应创建三级目录且重复执行仍返回 0, 实际: first_rc=${first_rc} second_rc=${second_rc} existing=${depth}/3 log='$(cat "${TEST_DIR}/mkdir.log")'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
