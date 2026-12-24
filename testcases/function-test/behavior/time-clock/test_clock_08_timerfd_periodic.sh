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
# @Desc   : time-clock 08: a periodic timerfd delivers exactly the expected number of ticks
# @TC     : TC-FT-CLOCK-08

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_time.sh"

EXECUTE_T=120
TEST_DIR="/tmp/ft_w5_clock_08"
INTERVAL_MS=50
TICKS=5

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

    line=$(w5_clock_run timerfd "${INTERVAL_MS}" "${TICKS}" periodic)
    fired=$(w5_clock_get "${line}" fired)
    elapsed=$(w5_clock_get "${line}" elapsed_ms)
    if [ -z "${fired}" ] || [ -z "${elapsed}" ]; then
        LOG_ERROR "Precondition failed: periodic timerfd probe returned '${line}'"
        exit 1
    fi
    duration_ok="no"
    lower=$((INTERVAL_MS * TICKS - 50))
    upper=$((INTERVAL_MS * TICKS * 3))
    [ "${elapsed}" -ge "${lower}" ] && [ "${elapsed}" -le "${upper}" ] && duration_ok="yes"
    LOG_INFO "fired=${fired} elapsed_ms=${elapsed} window=${lower}..${upper}"

    assert_eq "fired=${fired} elapsed_within_window=${duration_ok}" \
        "fired=${TICKS} elapsed_within_window=yes" \
        "5 ticks of a 50ms periodic timer must arrive as 5 expirations within 200..750ms"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
