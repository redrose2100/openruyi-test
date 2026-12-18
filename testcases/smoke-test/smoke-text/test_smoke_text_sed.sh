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
# @Desc      :   Smoke test: sed substitutes in place without touching other lines
# @TC        :   TC-SMOKE-TEXT-02
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_text_sed"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    printf 'name=old\nkeep=me\npath=/old/dir\n' >"${TEST_DIR}/data.txt"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    sed -i 's/^name=old$/name=new/; s#^path=/old/dir$#path=/new/dir#' "${TEST_DIR}/data.txt" >"${TEST_DIR}/sed.log" 2>&1
    sed_rc=$?
    printf 'name=new\nkeep=me\npath=/new/dir\n' >"${TEST_DIR}/expected.txt"

    test "${sed_rc}" -eq 0 && [ "$(sha256sum <"${TEST_DIR}/data.txt")" = "$(sha256sum <"${TEST_DIR}/expected.txt")" ]
    CHECK_RESULT $? 0 0 "sed -i 应只替换两处并保留 keep 行, 实际: rc=${sed_rc} content='$(tr '\n' '|' <"${TEST_DIR}/data.txt")' log='$(cat "${TEST_DIR}/sed.log")'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
