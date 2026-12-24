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
# @Desc   : time-clock 02: CLOCK_BOOTTIME never lags CLOCK_MONOTONIC and both advance
# @TC     : TC-FT-CLOCK-02

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_time.sh"

EXECUTE_T=120
TEST_DIR="/tmp/ft_w5_clock_02"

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
    mono_first=$(w5_clock_get "${first}" monotonic)
    boot_first=$(w5_clock_get "${first}" boottime)
    if [ -z "${mono_first}" ] || [ -z "${boot_first}" ] || [ "${mono_first}" -le 0 ] 2>/dev/null || [ "${boot_first}" -le 0 ] 2>/dev/null; then
        LOG_ERROR "Precondition failed: cannot read CLOCK_MONOTONIC/CLOCK_BOOTTIME (probe='${first}')"
        exit 1
    fi
    sleep 1
    second=$(w5_clock_run read)
    mono_second=$(w5_clock_get "${second}" monotonic)
    boot_second=$(w5_clock_get "${second}" boottime)
    mono_advanced=$((mono_second - mono_first))
    boot_advanced=$((boot_second - boot_first))
    gap_ms=$(w5_ns_to_ms $((boot_second - mono_second)))
    ordered="no"
    [ "${boot_second}" -ge "${mono_second}" ] && ordered="yes"
    advanced="no"
    [ "${mono_advanced}" -ge 900000000 ] && [ "${boot_advanced}" -ge 900000000 ] && advanced="yes"
    gap_small="no"
    [ "${gap_ms}" -ge 0 ] && [ "${gap_ms}" -le 5000 ] && gap_small="yes"
    LOG_INFO "mono_advanced_ns=${mono_advanced} boot_advanced_ns=${boot_advanced} gap_ms=${gap_ms} ordered=${ordered}"

    assert_eq "boottime_ge_monotonic=${ordered} both_advanced_1s=${advanced} suspend_gap_le_5s=${gap_small}" \
        "boottime_ge_monotonic=yes both_advanced_1s=yes suspend_gap_le_5s=yes" \
        "CLOCK_BOOTTIME must be monotonic plus suspend time: >= CLOCK_MONOTONIC, same rate, no suspend here"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
