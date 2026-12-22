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
# @Desc      :   Smoke test: /var/log is writable for the logging stack
# @TC        :   TC-SMOKE-FS-02
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_fs_var_log_writable"
LOG_FILE="/var/log/smoke-var-log-writable.log"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    rm -f "${LOG_FILE}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    printf 'smoke var log line\n' >"${LOG_FILE}" 2>"${TEST_DIR}/write.err"
    write_rc=$?
    lines=$(grep -c 'smoke var log line' "${LOG_FILE}" 2>/dev/null)
    dir_perm=$(stat -c '%a' /var/log 2>/dev/null)

    test "${write_rc}" -eq 0 && test -f "${LOG_FILE}" && test "${lines}" -eq 1
    CHECK_RESULT $? 0 0 "/var/log 应可写入并保留内容, 实际: write_rc=${write_rc} file='${LOG_FILE}' lines=${lines} dir_perm='${dir_perm}' stderr='$(cat "${TEST_DIR}/write.err")'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -f "${LOG_FILE}"
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
