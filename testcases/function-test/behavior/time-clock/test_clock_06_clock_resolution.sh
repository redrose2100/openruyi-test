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
# @Desc   : time-clock 06: the coarse clocks are coarser than the precise ones, not finer
# @TC     : TC-FT-CLOCK-06

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_time.sh"

EXECUTE_T=120
TEST_DIR="/tmp/ft_w5_clock_06"
FINE_LIMIT_NS=10000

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

    line=$(w5_clock_run res)
    mono=$(w5_clock_get "${line}" monotonic)
    realtime=$(w5_clock_get "${line}" realtime)
    coarse=$(w5_clock_get "${line}" realtime_coarse)
    if [ -z "${mono}" ] || [ -z "${realtime}" ] || [ -z "${coarse}" ]; then
        LOG_ERROR "Precondition failed: clock_getres probe returned '${line}'"
        exit 1
    fi
    fine="no"
    [ "${mono}" -gt 0 ] && [ "${mono}" -le "${FINE_LIMIT_NS}" ] && [ "${realtime}" -gt 0 ] && [ "${realtime}" -le "${FINE_LIMIT_NS}" ] && fine="yes"
    coarse_order="no"
    [ "${coarse}" -ge "${realtime}" ] && coarse_order="yes"
    LOG_INFO "monotonic_res_ns=${mono} realtime_res_ns=${realtime} coarse_res_ns=${coarse}"

    assert_eq "fine_clocks_le_${FINE_LIMIT_NS}ns=${fine} coarse_ge_realtime=${coarse_order}" \
        "fine_clocks_le_${FINE_LIMIT_NS}ns=yes coarse_ge_realtime=yes" \
        "CLOCK_MONOTONIC/REALTIME must resolve to <=10us while REALTIME_COARSE must not be finer than them"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
