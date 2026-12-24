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
# @Desc   : time-clock 17: CLOCK_MONOTONIC_RAW and CLOCK_MONOTONIC advance at the same rate
# @TC     : TC-FT-CLOCK-17

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_time.sh"

EXECUTE_T=180
TEST_DIR="/tmp/ft_w5_clock_17"
TOLERANCE_MS=100

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    w5_require_tools python3 sleep
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    first=$(w5_clock_run read)
    raw_first=$(w5_clock_get "${first}" monotonic_raw)
    mono_first=$(w5_clock_get "${first}" monotonic)
    if [ -z "${raw_first}" ] || [ -z "${mono_first}" ] || [ "${raw_first}" -le 0 ] 2>/dev/null; then
        LOG_ERROR "Precondition failed: CLOCK_MONOTONIC_RAW unavailable (probe='${first}')"
        exit 1
    fi
    sleep 1
    second=$(w5_clock_run read)
    raw_second=$(w5_clock_get "${second}" monotonic_raw)
    mono_second=$(w5_clock_get "${second}" monotonic)
    mono_delta=$(w5_ns_to_ms $((mono_second - mono_first)))
    raw_delta=$(w5_ns_to_ms $((raw_second - raw_first)))
    drift=$((raw_delta - mono_delta))
    [ "${drift}" -lt 0 ] && drift=$((-drift))
    drift_ok="no"
    [ "${drift}" -le "${TOLERANCE_MS}" ] && drift_ok="yes"
    advancing="no"
    [ "${raw_delta}" -ge 900 ] && [ "${mono_delta}" -ge 900 ] && advancing="yes"
    LOG_INFO "mono_delta_ms=${mono_delta} raw_delta_ms=${raw_delta} drift_ms=${drift}"

    assert_eq "both_advanced_1s=${advancing} drift_le_${TOLERANCE_MS}ms=${drift_ok}" \
        "both_advanced_1s=yes drift_le_${TOLERANCE_MS}ms=yes" \
        "the raw and slewed monotonic clocks must measure the same rate within ${TOLERANCE_MS}ms per second"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
