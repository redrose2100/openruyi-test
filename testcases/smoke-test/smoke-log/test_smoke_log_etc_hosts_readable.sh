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
# @Desc      :   Smoke test: /etc/hosts is readable, well formed and maps localhost
# @TC        :   TC-SMOKE-LOG-09
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_log_etc_hosts_readable"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    test -r /etc/hosts
    readable=$?
    cp /etc/hosts "${TEST_DIR}/hosts.snapshot" 2>"${TEST_DIR}/copy.err"
    copy_rc=$?
    entries=$(grep -vcE '^[[:space:]]*(#|$)' /etc/hosts 2>/dev/null)
    malformed=$(awk '!/^[[:space:]]*#/ && NF > 0 && NF < 2 {print}' /etc/hosts 2>/dev/null | wc -l)
    loopback=$(grep -cE '^127\.0\.0\.1[[:space:]]' /etc/hosts 2>/dev/null)

    test "${readable}" -eq 0 && test "${copy_rc}" -eq 0 && test "${entries}" -ge 1 && test "${malformed}" -eq 0 && test "${loopback}" -ge 1
    CHECK_RESULT $? 0 0 "/etc/hosts 应可读、每行至少两列且含 127.0.0.1 映射, 实际: readable=${readable} copy_rc=${copy_rc} entries=${entries} malformed=${malformed} loopback=${loopback} stderr='$(cat "${TEST_DIR}/copy.err")'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
