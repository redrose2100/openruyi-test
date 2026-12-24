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
# @Desc   : sched-oom 04: memory.high throttles without killing, memory.max is not reached
# @TC     : TC-FT-SCHED-04

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_sched.sh"

EXECUTE_T=180
TEST_DIR="/tmp/ft_w5_sched_04"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    w5_cg_up ft_w5_sched_04 memory
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    printf '32M\n' >"${W5_CG}/memory.high"
    printf '1G\n' >"${W5_CG}/memory.max"
    high_limit=$(cat "${W5_CG}/memory.high" 2>/dev/null)
    w5_cg_spawn "${W5_CG}" "${TEST_DIR}/worker.log" python3 "${W5_PROBE}" alloc $((48 * 1024 * 1024)) 6
    worker=${W5_PID}
    w5_wait_grep '^high [1-9]' "${W5_CG}/memory.events" 100
    high=$(w5_mem_event high)
    oom_kill=$(w5_mem_event oom_kill)
    sleep 1
    alive="no"
    w5_alive "${worker}" && alive="yes"
    throttled="no"
    [ -n "${high}" ] && [ "${high}" -ge 1 ] 2>/dev/null && throttled="yes"
    no_kill="yes"
    [ -n "${oom_kill}" ] && [ "${oom_kill}" -ge 1 ] 2>/dev/null && no_kill="no"
    LOG_INFO "memory.high=${high_limit} high=${high:-<none>} oom_kill=${oom_kill:-<none>} alive=${alive} worker_log='$(w5_evidence "${TEST_DIR}/worker.log")'"

    assert_eq "high_events=${throttled} oom_kills=${no_kill} worker_alive=${alive}" \
        "high_events=yes oom_kills=yes worker_alive=yes" \
        "memory.high must throttle (high counter) without killing the task while memory.max is 1G"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    w5_cg_cleanup
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
