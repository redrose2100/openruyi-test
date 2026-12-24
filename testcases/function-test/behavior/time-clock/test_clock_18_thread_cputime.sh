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
# @Desc   : time-clock 18: CLOCK_THREAD_CPUTIME charges the busy loop of the calling thread
# @TC     : TC-FT-CLOCK-18

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_time.sh"

EXECUTE_T=120
TEST_DIR="/tmp/ft_w5_clock_18"
BURN_MS=500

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

    line=$(w5_clock_run thread-cpu "${BURN_MS}")
    thread_ms=$(w5_clock_get "${line}" thread_cpu_ms)
    wall_ms=$(w5_clock_get "${line}" wall_ms)
    if [ -z "${thread_ms}" ] || [ -z "${wall_ms}" ]; then
        LOG_ERROR "Precondition failed: thread cpu probe returned '${line}'"
        exit 1
    fi
    charged="no"
    [ "${thread_ms}" -ge 300 ] && [ "${thread_ms}" -le 1200 ] && charged="yes"
    within_wall="no"
    [ "${thread_ms}" -le "${wall_ms}" ] && within_wall="yes"
    LOG_INFO "thread_cpu_ms=${thread_ms} wall_ms=${wall_ms} burn_ms=${BURN_MS}"

    assert_eq "thread_cpu_charged=${charged} cpu_le_wall=${within_wall}" \
        "thread_cpu_charged=yes cpu_le_wall=yes" \
        "a 500ms busy loop must charge roughly 500ms to CLOCK_THREAD_CPUTIME and never exceed wall time"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
