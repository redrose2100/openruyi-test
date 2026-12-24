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
# @Desc   : sched-oom 15: chrt -r 20 selects SCHED_RR with rt_priority 20
# @TC     : TC-FT-SCHED-15

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_sched.sh"

EXECUTE_T=120
TEST_DIR="/tmp/ft_w5_sched_15"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    w5_require_tools chrt
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    chrt -r 20 sleep 30 >"${TEST_DIR}/chrt.log" 2>&1 &
    pid=$!
    W5_PIDS+=("${pid}")
    sleep 1
    policy=$(w5_policy "${pid}")
    rtprio=$(w5_rtprio "${pid}")
    chrt_line=$(chrt -p "${pid}" 2>&1 | tr '\n' '|')
    LOG_INFO "pid=${pid} policy=${policy:-<none>} rt_priority=${rtprio:-<none>} chrt -p='${chrt_line}' log='$(w5_evidence "${TEST_DIR}/chrt.log")'"

    assert_eq "policy_field=${policy:-<none>} rt_priority=${rtprio:-<none>}" \
        "policy_field=2 rt_priority=20" \
        "chrt -r 20 must show SCHED_RR (policy 2) with rt_priority 20 for a root caller"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    w5_reap_all
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
