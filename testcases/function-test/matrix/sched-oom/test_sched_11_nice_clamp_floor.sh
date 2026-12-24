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
# @Desc   : sched-oom 11: nice -30 is clamped to the floor -20, not accepted as is
# @TC     : TC-FT-SCHED-11

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_sched.sh"

EXECUTE_T=120
TEST_DIR="/tmp/ft_w5_sched_11"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    nice -n -30 sleep 30 >"${TEST_DIR}/nice.log" 2>&1 &
    pid=$!
    W5_PIDS+=("${pid}")
    sleep 1
    actual=$(w5_nice "${pid}")
    LOG_INFO "pid=${pid} /proc/${pid}/stat nice=${actual:-<none>} nice_log='$(w5_evidence "${TEST_DIR}/nice.log")'"

    assert_eq "requested_nice=-30 applied_nice=${actual:-<none>}" \
        "requested_nice=-30 applied_nice=-20" \
        "the kernel must clamp nice -30 to the -20 floor instead of keeping -30"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    w5_reap_all
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
