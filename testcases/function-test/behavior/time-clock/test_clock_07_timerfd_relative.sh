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
# @Desc   : time-clock 07: a 100ms timerfd expires close to 100ms, not early and not seconds late
# @TC     : TC-FT-CLOCK-07

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_time.sh"

EXECUTE_T=120
TEST_DIR="/tmp/ft_w5_clock_07"
INTERVAL_MS=100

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

    line=$(w5_clock_run timerfd "${INTERVAL_MS}" 1 once)
    fired=$(w5_clock_get "${line}" fired)
    first_ms=$(w5_clock_get "${line}" first_ms)
    if [ -z "${fired}" ] || [ -z "${first_ms}" ]; then
        LOG_ERROR "Precondition failed: timerfd probe returned '${line}'"
        exit 1
    fi
    in_window="no"
    [ "${first_ms}" -ge 80 ] && [ "${first_ms}" -le 400 ] && in_window="yes"
    LOG_INFO "fired=${fired} first_expiry_ms=${first_ms} probe='${line}'"

    assert_eq "fired=${fired} first_expiry_within_80_400ms=${in_window}" \
        "fired=1 first_expiry_within_80_400ms=yes" \
        "a 100ms relative timerfd must expire once between 80ms and 400ms (no immediate or missed expiry)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
