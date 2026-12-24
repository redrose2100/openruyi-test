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
# @Desc   : time-clock 14: the RT bandwidth defaults keep runtime below period and nonzero
# @TC     : TC-FT-CLOCK-14

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_time.sh"

EXECUTE_T=120
TEST_DIR="/tmp/ft_w5_clock_14"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    period=$(cat /proc/sys/kernel/sched_rt_period_us 2>"${TEST_DIR}/period.err")
    runtime=$(cat /proc/sys/kernel/sched_rt_runtime_us 2>"${TEST_DIR}/runtime.err")
    if [ -z "${period}" ] || [ -z "${runtime}" ]; then
        LOG_ERROR "Precondition failed: cannot read sched_rt_period_us/sched_rt_runtime_us (period='${period}' runtime='${runtime}' errors='$(w5_evidence "${TEST_DIR}/runtime.err")')"
        exit 1
    fi
    ordered="no"
    [ "${period}" -gt 0 ] && [ "${runtime}" -gt 0 ] && [ "${runtime}" -lt "${period}" ] && ordered="yes"
    LOG_INFO "sched_rt_period_us=${period} sched_rt_runtime_us=${runtime}"

    assert_eq "period_positive=$([ "${period}" -gt 0 ] && echo yes || echo no) runtime_below_period=${ordered}" \
        "period_positive=yes runtime_below_period=yes" \
        "the default RT bandwidth must reserve some period for other tasks: 0 < runtime < period"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
