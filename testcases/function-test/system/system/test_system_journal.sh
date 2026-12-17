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
# @Date      :   2026-12-17
# @License   :   Mulan PSL v2
# @Desc      :   system logs are collected by journald or rsyslog
# @TC        :   TC-TR-0006-01
# @Upstream  :   testcases/functional/system/TC-TR-0006-01.md
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

TEST_DIR="/tmp/oe_test_system_journal"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    if ! command -v systemctl >/dev/null 2>&1; then
        LOG_WARN "skip: systemctl is not available, systemd is required"
        exit 255
    fi
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."
    journald_state=$(systemctl is-active systemd-journald 2>/dev/null)
    rsyslog_state=$(systemctl is-active rsyslog 2>/dev/null)

    # Expected result 1: at least one of journald and rsyslog is active.
    if [ "${journald_state}" = "active" ] || [ "${rsyslog_state}" = "active" ]; then
        service_log_ok=0
    else
        service_log_ok=1
    fi
    CHECK_RESULT "${service_log_ok}" 0 0 "neither systemd-journald nor rsyslog is active: journald='${journald_state}' rsyslog='${rsyslog_state}'"

    # Expected result 2a: journalctl -aeb has non-empty output.
    if [ "${journald_state}" = "active" ]; then
        journalctl -aeb >"${TEST_DIR}/journal.log" 2>&1
        journalctl_rc=$?
        journal_bytes=$(wc -c <"${TEST_DIR}/journal.log")
        test "${journalctl_rc}" -eq 0 && test "${journal_bytes}" -gt 0
        CHECK_RESULT $? 0 0 "journalctl -aeb is empty for the current boot, rc=${journalctl_rc} bytes=${journal_bytes}"
    fi

    # Expected result 2b: the rsyslog auth log has non-empty output.
    if [ "${rsyslog_state}" = "active" ]; then
        auth_log=$(awk -F'[: ]+' '$1 ~ /auth/ {print $2; exit}' /etc/rsyslog.conf 2>/dev/null)
        [ -z "${auth_log}" ] && auth_log="/var/log/auth"
        test -s "${auth_log}" && test "$(wc -c <"${auth_log}")" -gt 0
        CHECK_RESULT $? 0 0 "rsyslog auth log '${auth_log}' is empty"
    fi

    # Expected result 3: the newest entry is within a minute-level window of now.
    journalctl -b -n 1 -o short-unix >"${TEST_DIR}/latest.log" 2>&1
    newest_ts=$(awk 'NR==1 {print int($1)}' "${TEST_DIR}/latest.log")
    now_ts=$(date +%s)
    test -n "${newest_ts}" && test $((now_ts - newest_ts)) -lt 600
    CHECK_RESULT $? 0 0 "newest journal entry is not current: '$(cat "${TEST_DIR}/latest.log")'"
    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    DNF_REMOVE 1
    LOG_INFO "End to restore the test environment."
}

main "$@"
