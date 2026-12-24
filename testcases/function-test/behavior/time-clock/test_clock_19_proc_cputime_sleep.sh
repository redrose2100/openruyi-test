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
# @Desc   : time-clock 19: sleeping does not charge CLOCK_PROCESS_CPUTIME, only wall time
# @TC     : TC-FT-CLOCK-19

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_time.sh"

EXECUTE_T=120
TEST_DIR="/tmp/ft_w5_clock_19"
SLEEP_MS=500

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

    line=$(w5_clock_run proc-cpu-sleep "${SLEEP_MS}")
    proc_ms=$(w5_clock_get "${line}" proc_cpu_ms)
    wall_ms=$(w5_clock_get "${line}" wall_ms)
    if [ -z "${proc_ms}" ] || [ -z "${wall_ms}" ]; then
        LOG_ERROR "Precondition failed: process cpu probe returned '${line}'"
        exit 1
    fi
    cpu_small="no"
    [ "${proc_ms}" -le 100 ] && cpu_small="yes"
    wall_real="no"
    [ "${wall_ms}" -ge 450 ] && [ "${wall_ms}" -le 900 ] && wall_real="yes"
    LOG_INFO "proc_cpu_ms=${proc_ms} wall_ms=${wall_ms} sleep_ms=${SLEEP_MS}"

    assert_eq "cpu_time_le_100ms=${cpu_small} wall_time_about_500ms=${wall_real}" \
        "cpu_time_le_100ms=yes wall_time_about_500ms=yes" \
        "a 500ms sleep must cost wall time, not process CPU time (they are different clocks)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
