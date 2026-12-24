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
# @Desc   : time-clock 09: re-arming a 5s timerfd for 100ms replaces the pending expiry
# @TC     : TC-FT-CLOCK-09

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_time.sh"

EXECUTE_T=120
TEST_DIR="/tmp/ft_w5_clock_09"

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

    line=$(w5_clock_run timerfd-rearm)
    before=$(w5_clock_get "${line}" remaining_before_ms)
    after=$(w5_clock_get "${line}" remaining_after_ms)
    fired=$(w5_clock_get "${line}" fired)
    waited=$(w5_clock_get "${line}" waited_ms)
    if [ -z "${before}" ] || [ -z "${after}" ] || [ -z "${waited}" ]; then
        LOG_ERROR "Precondition failed: timerfd re-arm probe returned '${line}'"
        exit 1
    fi
    armed_5s="no"
    [ "${before}" -ge 4000 ] && armed_5s="yes"
    rearmed_100ms="no"
    [ "${after}" -le 200 ] && [ "${after}" -ge 0 ] && rearmed_100ms="yes"
    fired_fast="no"
    [ "${fired}" = "1" ] && [ "${waited}" -le 1000 ] && fired_fast="yes"
    LOG_INFO "remaining_before_ms=${before} remaining_after_ms=${after} fired=${fired} waited_ms=${waited}"

    assert_eq "armed_5s=${armed_5s} rearmed_100ms=${rearmed_100ms} fired_within_1s=${fired_fast}" \
        "armed_5s=yes rearmed_100ms=yes fired_within_1s=yes" \
        "timerfd_settime on an armed timer must replace the deadline, not queue a second one"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
