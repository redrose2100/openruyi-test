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
# @Desc   : sched-oom 03: with oom.group=0 the cgroup stays usable after one victim is killed
# @TC     : TC-FT-SCHED-03

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_sched.sh"

EXECUTE_T=180
TEST_DIR="/tmp/ft_w5_sched_03"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    w5_cg_up ft_w5_sched_03 memory
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    printf '0\n' >"${W5_CG}/memory.oom.group"
    printf '64M\n' >"${W5_CG}/memory.max"
    group_value=$(cat "${W5_CG}/memory.oom.group" 2>/dev/null)
    w5_cg_spawn "${W5_CG}" "${TEST_DIR}/victim.log" python3 "${W5_PROBE}" alloc $((96 * 1024 * 1024)) 5
    w5_wait_grep '^oom_kill [1-9]' "${W5_CG}/memory.events" 120
    oom_kill=$(w5_mem_event oom_kill)
    w5_cg_spawn "${W5_CG}" "${TEST_DIR}/survivor.log" python3 "${W5_PROBE}" alloc $((8 * 1024 * 1024)) 5
    survivor=${W5_PID}
    sleep 2
    survived="no"
    w5_alive "${survivor}" && survived="yes"
    LOG_INFO "oom_group=${group_value} oom_kill=${oom_kill:-<none>} survivor=${survivor} alive=${survived} survivor_log='$(w5_evidence "${TEST_DIR}/survivor.log")'"

    assert_eq "oom_group=${group_value} oom_kill_seen=$([ -n "${oom_kill}" ] && [ "${oom_kill}" -ge 1 ] 2>/dev/null && echo yes || echo no) survivor_alive=${survived}" \
        "oom_group=0 oom_kill_seen=yes survivor_alive=yes" \
        "after a single OOM victim the cgroup must accept and run a new task (oom.group=0)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    w5_cg_cleanup
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
