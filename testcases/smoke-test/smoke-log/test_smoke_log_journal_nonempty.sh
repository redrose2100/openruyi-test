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
# @Desc      :   Smoke test: the journal contains entries for the current boot
# @TC        :   TC-SMOKE-LOG-05
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_log_journal_nonempty"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    journalctl -q -n 20 --no-pager >"${TEST_DIR}/journal.log" 2>"${TEST_DIR}/journal.err"
    journal_rc=$?
    lines=$(grep -cE '^[A-Z][a-z]{2} [ 0-9][0-9] [0-9]{2}:[0-9]{2}:[0-9]{2} ' "${TEST_DIR}/journal.log")
    boot_entries=$(journalctl -q -b 0 --no-pager -o short 2>>"${TEST_DIR}/journal.err" | grep -c .)

    test "${journal_rc}" -eq 0 && test "${lines}" -ge 1 && test "${boot_entries}" -ge 1
    CHECK_RESULT $? 0 0 "journalctl 应至少返回一条带时间戳的本次启动日志, 实际: rc=${journal_rc} timestamped=${lines} boot_entries=${boot_entries} stderr='$(head -n 3 "${TEST_DIR}/journal.err" | tr '\n' '|')'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
