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
# @Desc      :   Smoke test: chown sets the numeric owner and group of a file
# @TC        :   TC-SMOKE-CMD-09
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_cmd_chown"
TARGET_UID=65534
TARGET_GID=65534

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    printf 'owned-payload\n' >"${TEST_DIR}/owned.txt"
    chown 0:0 "${TEST_DIR}/owned.txt"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    chown "${TARGET_UID}:${TARGET_GID}" "${TEST_DIR}/owned.txt" >"${TEST_DIR}/chown.log" 2>&1
    chown_rc=$?
    owner_group=$(stat -c '%u:%g' "${TEST_DIR}/owned.txt" 2>/dev/null)

    test "${chown_rc}" -eq 0 && test "${owner_group}" = "${TARGET_UID}:${TARGET_GID}"
    CHECK_RESULT $? 0 0 "chown 后属主应为 ${TARGET_UID}:${TARGET_GID}, 实际: rc=${chown_rc} owner_group='${owner_group}' log='$(cat "${TEST_DIR}/chown.log")'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
