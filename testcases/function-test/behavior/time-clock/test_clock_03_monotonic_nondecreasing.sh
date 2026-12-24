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
# @Desc   : time-clock 03: 100000 consecutive CLOCK_MONOTONIC reads never go backwards
# @TC     : TC-FT-CLOCK-03

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_time.sh"

EXECUTE_T=180
TEST_DIR="/tmp/ft_w5_clock_03"
SAMPLES=100000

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

    line=$(w5_clock_run monotonic-scan "${SAMPLES}")
    backwards=$(w5_clock_get "${line}" backwards)
    samples=$(w5_clock_get "${line}" samples)
    if [ -z "${backwards}" ]; then
        LOG_ERROR "Precondition failed: monotonic scan produced no result (probe='${line}')"
        exit 1
    fi
    LOG_INFO "samples=${samples} backwards=${backwards}"

    assert_eq "samples=${samples} backwards_steps=${backwards}" \
        "samples=${SAMPLES} backwards_steps=0" \
        "CLOCK_MONOTONIC must be non-decreasing across ${SAMPLES} reads (POSIX monotonicity)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
