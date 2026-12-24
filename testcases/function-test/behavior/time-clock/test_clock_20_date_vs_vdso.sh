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
# @Desc   : time-clock 20: date(1) and clock_gettime(CLOCK_REALTIME) agree within 2s
# @TC     : TC-FT-CLOCK-20

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_time.sh"

EXECUTE_T=120
TEST_DIR="/tmp/ft_w5_clock_20"
TOLERANCE_S=2

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    w5_require_tools python3 date
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    line=$(w5_clock_run read)
    realtime_ns=$(w5_clock_get "${line}" realtime)
    if [ -z "${realtime_ns}" ] || [ "${realtime_ns}" -le 0 ] 2>/dev/null; then
        LOG_ERROR "Precondition failed: cannot read CLOCK_REALTIME (probe='${line}')"
        exit 1
    fi
    realtime_s=$((realtime_ns / 1000000000))
    date_s=$(date +%s)
    diff=$((date_s - realtime_s))
    [ "${diff}" -lt 0 ] && diff=$((-diff))
    agree="no"
    [ "${diff}" -le "${TOLERANCE_S}" ] && agree="yes"
    LOG_INFO "clock_gettime_s=${realtime_s} date_s=${date_s} diff_s=${diff}"

    assert_eq "realtime_source_agrees_with_date=${agree}" \
        "realtime_source_agrees_with_date=yes" \
        "date(1) and clock_gettime(CLOCK_REALTIME) must report the same second within ${TOLERANCE_S}s"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
