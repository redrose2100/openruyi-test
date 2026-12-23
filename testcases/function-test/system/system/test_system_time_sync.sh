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
# @Desc      :   time synchronisation service is enabled and synchronised
# @TC        :   TC-TR-0005-01
# @Upstream  :   testcases/functional/system/TC-TR-0005-01.md
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    TEST_DIR="/tmp/oe_test_system_time_sync"
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    if ! command -v systemctl >/dev/null 2>&1; then
        LOG_ERROR "systemctl is not available, systemd is required by this case"
        exit 1
    fi
    # A time-sync service that is installed but not enabled is exactly the
    # configuration defect this case looks for, so it is red, not a skip.
    if ! systemctl is-enabled systemd-timesyncd >/dev/null 2>&1 && ! systemctl is-enabled chronyd >/dev/null 2>&1; then
        LOG_ERROR "neither systemd-timesyncd nor chronyd is installed/enabled: time synchronisation is not configured"
        exit 1
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."
    ts_enabled=$(systemctl is-enabled systemd-timesyncd 2>/dev/null)
    chrony_enabled=$(systemctl is-enabled chronyd 2>/dev/null)
    timesyncd_state=$(systemctl is-active systemd-timesyncd 2>/dev/null)
    chrony_state=$(systemctl is-active chronyd 2>/dev/null)

    # Expected result 1: exactly one of the two services is enabled.
    timesyncd_on=0
    chrony_on=0
    [ "${ts_enabled}" = "enabled" ] && timesyncd_on=1
    [ "${chrony_enabled}" = "enabled" ] && chrony_on=1
    test $((timesyncd_on + chrony_on)) -eq 1
    CHECK_RESULT $? 0 0 "expected exactly one enabled time service, timesyncd='${ts_enabled}' chronyd='${chrony_enabled}'"

    # Expected result 2: the enabled service is active, the other one is not.
    if [ "${timesyncd_on}" -eq 1 ]; then
        test "${timesyncd_state}" = "active" && test "${chrony_state}" != "active"
    else
        test "${chrony_state}" = "active" && test "${timesyncd_state}" != "active"
    fi
    CHECK_RESULT $? 0 0 "service active state mismatch: timesyncd='${timesyncd_state}' chronyd='${chrony_state}'"

    # Expected result 3a: timedatectl reports NTPSynchronized=yes for timesyncd.
    if [ "${timesyncd_on}" -eq 1 ]; then
        timedatectl_status=$(timedatectl show 2>"${TEST_DIR}/timedatectl.err")
        timedatectl_rc=$?
        test "${timedatectl_rc}" -eq 0 &&
            printf '%s\n' "${timedatectl_status}" | grep -q "^NTPSynchronized=yes$"
        CHECK_RESULT $? 0 0 "timedatectl show does not report NTPSynchronized=yes (rc=${timedatectl_rc}): ${timedatectl_status} $(cat "${TEST_DIR}/timedatectl.err")"
    fi

    # Expected result 3b: chronyc reports a synchronised tracking state.
    if [ "${chrony_on}" -eq 1 ]; then
        chronyc_tracking=$(chronyc tracking 2>&1)
        chronyc_rc=$?
        printf '%s\n' "${chronyc_tracking}" | grep -qE "Leap status[[:space:]]*:[[:space:]]*Normal"
        leap_ok=$?
        LOG_INFO "chronyc tracking (rc=${chronyc_rc}): $(printf '%s\n' "${chronyc_tracking}" | head -n 4 | tr '\n' '|')"
        # Verdict: chronyc itself succeeded and it reports a normal leap state.
        test "${chronyc_rc}" -eq 0 && test "${leap_ok}" -eq 0
        CHECK_RESULT $? 0 0 "chronyc tracking does not report Leap status Normal (rc=${chronyc_rc}): ${chronyc_tracking}"
    fi
    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    DNF_REMOVE 1

    LOG_INFO "End to restore the test environment."
}

main "$@"
