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
# @Desc      :   Smoke test: chmod applies the exact mode described by stat
# @TC        :   TC-SMOKE-CMD-08
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_cmd_chmod"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    printf '#!/bin/sh\necho ok\n' >"${TEST_DIR}/script.sh"
    chmod 600 "${TEST_DIR}/script.sh"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    chmod 640 "${TEST_DIR}/script.sh" >"${TEST_DIR}/chmod.log" 2>&1
    chmod_rc=$?
    mode=$(stat -c '%a' "${TEST_DIR}/script.sh" 2>/dev/null)
    chmod u+x "${TEST_DIR}/script.sh" >>"${TEST_DIR}/chmod.log" 2>&1
    exec_rc=$?
    exec_mode=$(stat -c '%a' "${TEST_DIR}/script.sh" 2>/dev/null)

    test "${chmod_rc}" -eq 0 && test "${exec_rc}" -eq 0 && test "${mode}" = "640" && test "${exec_mode}" = "740"
    CHECK_RESULT $? 0 0 "chmod 后权限应为 640 再 740, 实际: chmod_rc=${chmod_rc} mode='${mode}' exec_rc=${exec_rc} exec_mode='${exec_mode}' log='$(cat "${TEST_DIR}/chmod.log")'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
