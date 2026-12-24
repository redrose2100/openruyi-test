#!/usr/bin/bash

# Copyright (c) 2026. openRuyi contributors. ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-24
# @License: Mulan PSL v2
# @Desc   : time-clock 13: a CLOCK_MONOTONIC POSIX timer delivers SIGUSR1 at expiry
# @TC     : TC-FT-CLOCK-13

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_time.sh"

EXECUTE_T=120
TEST_DIR="/tmp/ft_w5_clock_13"
DELAY_MS=150

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    w5_require_tools python3
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    line=$(timeout 10 python3 "${W5_CLOCK}" posix-timer "${DELAY_MS}" 2>&1)
    probe_rc=$?
    rc=$(w5_clock_get "${line}" rc)
    fired=$(w5_clock_get "${line}" fired)
    elapsed=$(w5_clock_get "${line}" elapsed_ms)
    delivered="no"
    [ "${rc}" = "0" ] && [ "${fired}" = "1" ] && [ "${probe_rc}" -eq 0 ] && delivered="yes"
    in_window="no"
    [ -n "${elapsed}" ] && [ "${elapsed}" -ge 100 ] && [ "${elapsed}" -le 900 ] && in_window="yes"
    LOG_INFO "probe_rc=${probe_rc} rc=${rc} fired=${fired} elapsed_ms=${elapsed:-<none>} probe='${line}'"

    assert_eq "timer_create_ok=${delivered} signalled_within_window=${in_window}" \
        "timer_create_ok=yes signalled_within_window=yes" \
        "timer_create+timer_settime(150ms) must fire SIGUSR1 in 100..900ms (POSIX per-process timer)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
