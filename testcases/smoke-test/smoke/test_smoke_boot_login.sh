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
# @Desc      :   Smoke test: boot, login and basic commands
# @TC        :   TC-SMOKE-001
# @Upstream  :   testcases/smoke/TC-SMOKE-001.md
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

TEST_DIR="/tmp/oe_test_smoke_boot_login"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    DNF_INSTALL "systemd coreutils util-linux"
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    # Expected result 1: the system booted and reached the login stage.
    system_state=$(systemctl is-system-running 2>/dev/null)
    case "${system_state}" in
        running | degraded) system_booted=0 ;;
        *) system_booted=1 ;;
    esac
    CHECK_RESULT "${system_booted}" 0 0 "system did not finish booting, state=${system_state}"

    # Expected result 2: login succeeded (this script runs in the logged-in shell).
    login_name=$(whoami)
    test -n "${login_name}" && test "$(id -un)" = "${login_name}"
    CHECK_RESULT $? 0 0 "no valid login session was detected."

    # Expected result 3: echo/date/uname/ls/whoami all work. Each command is checked
    # by its exit status and, where it produces data, by the data itself.
    echo_ok=0
    [ "$(echo hello)" = "hello" ] && echo_ok=1
    date_year=$(date +%Y 2>>"${TEST_DIR}/basic.log")
    date_rc=$?
    uname_out=$(uname -s 2>>"${TEST_DIR}/basic.log")
    uname_rc=$?
    ls_rc=0
    ls / >/dev/null 2>>"${TEST_DIR}/basic.log" || ls_rc=$?
    whoami_out=$(whoami 2>>"${TEST_DIR}/basic.log")
    whoami_rc=$?
    LOG_INFO "basic commands: echo_ok=${echo_ok} date='${date_year}'(${date_rc}) uname='${uname_out}'(${uname_rc}) ls_rc=${ls_rc} whoami='${whoami_out}'(${whoami_rc})"
    test "${echo_ok}" -eq 1 && test "${date_rc}" -eq 0 && test -n "${date_year}" &&
        test "${uname_rc}" -eq 0 && test -n "${uname_out}" &&
        test "${ls_rc}" -eq 0 && test "${whoami_rc}" -eq 0 && test "${whoami_out}" = "${login_name}"
    CHECK_RESULT $? 0 0 "one of echo/date/uname/ls/whoami failed: $(cat "${TEST_DIR}/basic.log")"

    # Expected result 4: journal of this boot is non-empty and its newest entry is current.
    journalctl -b -n 1 -o short-unix >"${TEST_DIR}/journal.log" 2>&1
    journal_rc=$?
    journal_lines=$(wc -l <"${TEST_DIR}/journal.log")
    newest_ts=$(awk 'NR==1 {print int($1)}' "${TEST_DIR}/journal.log")
    now_ts=$(date +%s)
    test "${journal_rc}" -eq 0 && test "${journal_lines}" -gt 0 &&
        test -n "${newest_ts}" && test $((now_ts - newest_ts)) -lt 600
    CHECK_RESULT $? 0 0 "journalctl -b output is empty or its newest entry is not current: $(cat "${TEST_DIR}/journal.log")"
    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    DNF_REMOVE 1
    LOG_INFO "End to restore the test environment."
}

main "$@"
