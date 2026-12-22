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
# @Desc      :   Smoke test: ls lists exactly the created directory entries
# @TC        :   TC-SMOKE-CMD-01
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_cmd_ls"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}/dir/sub"
    printf 'alpha\n' >"${TEST_DIR}/dir/alpha.txt"
    printf 'beta\n' >"${TEST_DIR}/dir/beta.txt"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    ls -1 "${TEST_DIR}/dir" >"${TEST_DIR}/ls.out" 2>"${TEST_DIR}/ls.err"
    ls_rc=$?
    printf '%s\n' alpha.txt beta.txt sub | LC_ALL=C sort >"${TEST_DIR}/expected.out"
    LC_ALL=C sort "${TEST_DIR}/ls.out" >"${TEST_DIR}/sorted.out"
    [ "$(sha256sum <"${TEST_DIR}/sorted.out")" = "$(sha256sum <"${TEST_DIR}/expected.out")" ]

    test "${ls_rc}" -eq 0 && [ "$(sha256sum <"${TEST_DIR}/sorted.out")" = "$(sha256sum <"${TEST_DIR}/expected.out")" ]
    CHECK_RESULT $? 0 0 "ls 应列出 alpha.txt/beta.txt/sub 三项, 实际: rc=${ls_rc} entries='$(tr '\n' '|' <"${TEST_DIR}/ls.out")' stderr='$(cat "${TEST_DIR}/ls.err")'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
