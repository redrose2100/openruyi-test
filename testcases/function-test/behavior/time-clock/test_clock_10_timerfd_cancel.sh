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
# @Desc   : time-clock 10: disarming a timerfd clears it, no expiry is delivered afterwards
# @TC     : TC-FT-CLOCK-10

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_time.sh"

EXECUTE_T=120
TEST_DIR="/tmp/ft_w5_clock_10"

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

    line=$(w5_clock_run timerfd-cancel)
    rc=$(w5_clock_get "${line}" rc)
    remaining=$(w5_clock_get "${line}" remaining_ns)
    fired=$(w5_clock_get "${line}" fired)
    if [ -z "${rc}" ] || [ -z "${remaining}" ] || [ -z "${fired}" ]; then
        LOG_ERROR "Precondition failed: timerfd cancel probe returned '${line}'"
        exit 1
    fi
    cleared="no"
    [ "${rc}" = "0" ] && [ "${remaining}" = "0" ] && cleared="yes"
    silent="no"
    [ "${fired}" = "0" ] && silent="yes"
    LOG_INFO "disarm_rc=${rc} remaining_ns=${remaining} fired_after_disarm=${fired}"

    assert_eq "disarm_ok=${cleared} no_expiry_after_disarm=${silent}" \
        "disarm_ok=yes no_expiry_after_disarm=yes" \
        "a disarmed timerfd must report 0 remaining and deliver nothing in the following 400ms"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
