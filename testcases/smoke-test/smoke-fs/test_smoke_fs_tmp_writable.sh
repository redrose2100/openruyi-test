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
# @Desc      :   Smoke test: /tmp is a world-writable sticky directory
# @TC        :   TC-SMOKE-FS-03
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_fs_tmp_writable"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    tmp_mode=$(stat -c '%a' /tmp 2>"${TEST_DIR}/stat.err")
    stat_rc=$?
    printf 'tmp payload\n' >"${TEST_DIR}/probe.txt" 2>>"${TEST_DIR}/stat.err"
    write_rc=$?
    payload=$(cat "${TEST_DIR}/probe.txt" 2>/dev/null)

    test "${stat_rc}" -eq 0 && test "${write_rc}" -eq 0 && test "${tmp_mode}" = "1777" && test "${payload}" = "tmp payload"
    CHECK_RESULT $? 0 0 "/tmp 权限应为 1777 且可写, 实际: stat_rc=${stat_rc} mode='${tmp_mode}' write_rc=${write_rc} payload='${payload}' stderr='$(cat "${TEST_DIR}/stat.err")'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
