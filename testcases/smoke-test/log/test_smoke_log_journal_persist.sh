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
# @Date      :   2026-12-26
# @License   :   Mulan PSL v2
# @Desc      :   Smoke test: journal is persisted on disk (/var/log/journal exists)
# @TC        :   TC-SMOKE-LOG-13
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_log_journal_persist"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    # 企业级要求日志跨重启可查：默认 volatile（/run/log/journal）重启即丢。
    test -d /var/log/journal
    persist_dir_rc=$?
    storage=$(journalctl --disk-usage 2>"${TEST_DIR}/usage.err")
    boots=$(journalctl --list-boots --no-pager 2>/dev/null | grep -c .)

    test "${persist_dir_rc}" -eq 0
    CHECK_RESULT $? 0 0 "日志应落盘(/var/log/journal 存在), 实际: dir_exists=$(test -d /var/log/journal && echo yes || echo no) disk_usage='${storage}' boots_listed=${boots} stderr='$(tr '\n' '|' <"${TEST_DIR}/usage.err")'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
