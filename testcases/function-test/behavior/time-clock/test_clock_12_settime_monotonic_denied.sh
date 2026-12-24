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
# @Desc   : time-clock 12: clock_settime(CLOCK_MONOTONIC) is refused with EINVAL even for root
# @TC     : TC-FT-CLOCK-12

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_time.sh"

EXECUTE_T=120
TEST_DIR="/tmp/ft_w5_clock_12"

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

    before=$(w5_clock_get "$(w5_clock_run read)" monotonic)
    line=$(w5_clock_run settime-monotonic)
    rc=$(w5_clock_get "${line}" rc)
    errno_name=$(w5_clock_get "${line}" errno)
    after=$(w5_clock_get "$(w5_clock_run read)" monotonic)
    unchanged="no"
    [ -n "${before}" ] && [ -n "${after}" ] && [ "${before}" -le "${after}" ] && [ $((after - before)) -lt 5000000000 ] && unchanged="yes"
    LOG_INFO "rc=${rc} errno=${errno_name} mono_before=${before} mono_after=${after} probe='${line}'"

    assert_eq "settime_rc=${rc} errno=${errno_name} monotonic_still_running=${unchanged}" \
        "settime_rc=1 errno=EINVAL monotonic_still_running=yes" \
        "CLOCK_MONOTONIC must reject clock_settime with EINVAL and keep running at its own rate"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
