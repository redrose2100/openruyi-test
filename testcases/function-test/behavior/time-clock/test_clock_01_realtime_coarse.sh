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
# @Desc   : time-clock 01: CLOCK_REALTIME_COARSE is within 100ms of CLOCK_REALTIME
# @TC     : TC-FT-CLOCK-01

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_time.sh"

EXECUTE_T=120
TEST_DIR="/tmp/ft_w5_clock_01"
TOLERANCE_MS=100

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

    line=$(w5_clock_run read)
    realtime=$(w5_clock_get "${line}" realtime)
    coarse=$(w5_clock_get "${line}" realtime_coarse)
    if [ -z "${realtime}" ] || [ -z "${coarse}" ] || [ "${realtime}" -le 0 ] 2>/dev/null || [ "${coarse}" -le 0 ] 2>/dev/null; then
        LOG_ERROR "Precondition failed: cannot read CLOCK_REALTIME/CLOCK_REALTIME_COARSE (probe='${line}')"
        exit 1
    fi
    delta_ms=$(w5_ns_to_ms $((realtime - coarse)))
    [ "${delta_ms}" -lt 0 ] && delta_ms=$((-delta_ms))
    within="no"
    [ "${delta_ms}" -le "${TOLERANCE_MS}" ] && within="yes"
    LOG_INFO "realtime_ns=${realtime} coarse_ns=${coarse} delta_ms=${delta_ms}"

    assert_eq "delta_ms_le_${TOLERANCE_MS}=${within}" \
        "delta_ms_le_${TOLERANCE_MS}=yes" \
        "the coarse realtime clock must stay within ${TOLERANCE_MS}ms of the precise one"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
