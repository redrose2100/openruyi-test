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
# @Desc   : sched-oom 01: memory.oom.group=1 kills every task of the cgroup on OOM
# @TC     : TC-FT-SCHED-01

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_sched.sh"

EXECUTE_T=180
TEST_DIR="/tmp/ft_w5_sched_01"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    w5_cg_up ft_w5_sched_01 memory
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    printf '1\n' >"${W5_CG}/memory.oom.group"
    printf '64M\n' >"${W5_CG}/memory.max"
    group_value=$(cat "${W5_CG}/memory.oom.group" 2>/dev/null)
    limit=$(cat "${W5_CG}/memory.max" 2>/dev/null)
    pids=""
    for tag in a b c; do
        w5_cg_spawn "${W5_CG}" "${TEST_DIR}/${tag}.log" python3 "${W5_PROBE}" alloc $((48 * 1024 * 1024)) 20
        pids="${pids} ${W5_PID}"
    done
    w5_wait_grep '^oom_kill [1-9]' "${W5_CG}/memory.events" 120
    oom_kill=$(w5_mem_event oom_kill)
    alive=0
    for pid in ${pids}; do
        w5_alive "${pid}" && alive=$((alive + 1))
    done
    oom_seen="no"
    [ -n "${oom_kill}" ] && [ "${oom_kill}" -ge 1 ] 2>/dev/null && oom_seen="yes"
    LOG_INFO "memory.oom.group=${group_value} memory.max=${limit} oom_kill=${oom_kill:-<none>} children_alive=${alive} logs='$(w5_evidence "${TEST_DIR}/a.log")'"

    assert_eq "oom_group=${group_value} oom_kill_seen=${oom_seen} children_alive=${alive}" \
        "oom_group=1 oom_kill_seen=yes children_alive=0" \
        "memory.oom.group=1 must kill all three tasks of the cgroup when memory.max is hit"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    w5_cg_cleanup
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
