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
# @Desc   : sched-oom 02: memory.events counts both oom and oom_kill after an OOM
# @TC     : TC-FT-SCHED-02

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_sched.sh"

EXECUTE_T=180
TEST_DIR="/tmp/ft_w5_sched_02"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    w5_cg_up ft_w5_sched_02 memory
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    printf '64M\n' >"${W5_CG}/memory.max"
    w5_cg_spawn "${W5_CG}" "${TEST_DIR}/victim.log" python3 "${W5_PROBE}" alloc $((96 * 1024 * 1024)) 5
    victim=${W5_PID}
    w5_wait_grep '^oom_kill [1-9]' "${W5_CG}/memory.events" 120
    oom=$(w5_mem_event oom)
    oom_kill=$(w5_mem_event oom_kill)
    events_file=$(tr '\n' '|' <"${W5_CG}/memory.events" 2>/dev/null)
    oom_seen="no"
    [ -n "${oom}" ] && [ "${oom}" -ge 1 ] 2>/dev/null && oom_seen="yes"
    kill_seen="no"
    [ -n "${oom_kill}" ] && [ "${oom_kill}" -ge 1 ] 2>/dev/null && kill_seen="yes"
    LOG_INFO "victim=${victim} memory.events='${events_file}'"

    assert_eq "oom_counted=${oom_seen} oom_kill_counted=${kill_seen}" \
        "oom_counted=yes oom_kill_counted=yes" \
        "crossing memory.max must increment both oom and oom_kill in memory.events"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    w5_cg_cleanup
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
