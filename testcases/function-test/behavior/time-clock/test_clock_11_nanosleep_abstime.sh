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
# @Desc   : time-clock 11: clock_nanosleep TIMER_ABSTIME wakes at the absolute deadline
# @TC     : TC-FT-CLOCK-11

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_time.sh"

EXECUTE_T=120
TEST_DIR="/tmp/ft_w5_clock_11"
SLEEP_MS=200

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

    line=$(w5_clock_run nanosleep-abs "${SLEEP_MS}")
    rc=$(w5_clock_get "${line}" rc)
    elapsed=$(w5_clock_get "${line}" elapsed_ms)
    if [ -z "${rc}" ] || [ -z "${elapsed}" ]; then
        LOG_ERROR "Precondition failed: clock_nanosleep probe returned '${line}'"
        exit 1
    fi
    in_window="no"
    [ "${elapsed}" -ge 190 ] && [ "${elapsed}" -le 600 ] && in_window="yes"
    LOG_INFO "rc=${rc} elapsed_ms=${elapsed} requested_ms=${SLEEP_MS}"

    assert_eq "rc=${rc} elapsed_within_190_600ms=${in_window}" \
        "rc=0 elapsed_within_190_600ms=yes" \
        "clock_nanosleep(ABSTIME) must not return early and must not overshoot by seconds"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
