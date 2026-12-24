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
# @Desc   : time-clock 15: sched_rt_runtime_us=-1 disables throttling and is restored afterwards
# @TC     : TC-FT-CLOCK-15

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_time.sh"

EXECUTE_T=120
TEST_DIR="/tmp/ft_w5_clock_15"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    w5_require_tools sysctl
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    if ! snapshot_sysctl kernel.sched_rt_runtime_us; then
        LOG_ERROR "Precondition failed: cannot read kernel.sched_rt_runtime_us"
        exit 1
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    sysctl -q -w kernel.sched_rt_runtime_us=-1 >"${TEST_DIR}/write.log" 2>&1
    write_rc=$?
    readback=$(cat /proc/sys/kernel/sched_rt_runtime_us 2>/dev/null)
    period=$(cat /proc/sys/kernel/sched_rt_period_us 2>/dev/null)
    unlimited="no"
    [ "${readback}" = "-1" ] && unlimited="yes"
    LOG_INFO "write_rc=${write_rc} runtime_readback='${readback}' period=${period} write_log='$(w5_evidence "${TEST_DIR}/write.log")'"

    assert_eq "write_rc=${write_rc} runtime_is_minus_one=${unlimited}" \
        "write_rc=0 runtime_is_minus_one=yes" \
        "the documented -1 value must be accepted and read back as unlimited RT runtime"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    restore_sysctl
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
