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
# @Desc   : time-clock 04: a 60s CLOCK_REALTIME jump leaves CLOCK_MONOTONIC running at rate 1
# @TC     : TC-FT-CLOCK-04

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_time.sh"

EXECUTE_T=180
TEST_DIR="/tmp/ft_w5_clock_04"
STEP=60
MONO_TOLERANCE_MS=5000

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    w5_require_tools python3 date systemctl
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    w5_time_stop_sync
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    first=$(w5_clock_run read)
    mono_first=$(w5_clock_get "${first}" monotonic)
    if [ -z "${mono_first}" ]; then
        LOG_ERROR "Precondition failed: cannot read CLOCK_MONOTONIC (probe='${first}')"
        exit 1
    fi
    jump_line=$(w5_clock_run jump "${STEP}")
    jump_rc=$(w5_clock_get "${jump_line}" rc)
    second=$(w5_clock_run read)
    mono_second=$(w5_clock_get "${second}" monotonic)
    realtime_delta_s=$((($(w5_clock_get "${second}" realtime) - $(w5_clock_get "${first}" realtime)) / 1000000000))
    mono_delta_ms=$(w5_ns_to_ms $((mono_second - mono_first)))
    small="no"
    [ "${mono_delta_ms}" -le "${MONO_TOLERANCE_MS}" ] && small="yes"
    jumped="no"
    [ "${realtime_delta_s}" -ge ${STEP} ] && jumped="yes"
    LOG_INFO "jump_rc=${jump_rc} realtime_delta_s=${realtime_delta_s} monotonic_delta_ms=${mono_delta_ms} jump_line='${jump_line}'"

    assert_eq "jump_rc=${jump_rc} realtime_jumped=${jumped} monotonic_delta_le_${MONO_TOLERANCE_MS}ms=${small}" \
        "jump_rc=0 realtime_jumped=yes monotonic_delta_le_${MONO_TOLERANCE_MS}ms=yes" \
        "a realtime step must not move CLOCK_MONOTONIC beyond the elapsed wall time (POSIX I03)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    w5_time_restore_sync
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
