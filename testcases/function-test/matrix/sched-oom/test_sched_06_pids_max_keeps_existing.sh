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
# @Desc   : sched-oom 06: a task already inside the cgroup survives a fork storm that hits pids.max
# @TC     : TC-FT-SCHED-06

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_sched.sh"

EXECUTE_T=180
TEST_DIR="/tmp/ft_w5_sched_06"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    w5_cg_up ft_w5_sched_06 pids
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    w5_cg_spawn "${W5_CG}" "${TEST_DIR}/keeper.log" sleep 30
    keeper=${W5_PID}
    sleep 1
    printf '8\n' >"${W5_CG}/pids.max"
    limit=$(cat "${W5_CG}/pids.max" 2>/dev/null)
    current=$(cat "${W5_CG}/pids.current" 2>/dev/null)
    w5_cg_spawn "${W5_CG}" "${TEST_DIR}/storm.log" python3 "${W5_PROBE}" forkstorm 40 3
    w5_wait_grep '^forked=' "${TEST_DIR}/storm.log" 100
    line=$(grep -m1 '^forked=' "${TEST_DIR}/storm.log" 2>/dev/null)
    errno_name=$(printf '%s' "${line}" | sed -n 's/.*errno=\([A-Za-z0-9]*\).*/\1/p')
    survived="no"
    w5_alive "${keeper}" && survived="yes"
    LOG_INFO "pids.max=${limit} pids.current_at_start=${current} keeper=${keeper} keeper_alive=${survived} storm='${line}'"

    assert_eq "pids_max=${limit} keeper_alive=${survived} storm_errno=${errno_name:-<none>}" \
        "pids_max=8 keeper_alive=yes storm_errno=EAGAIN" \
        "hitting pids.max must reject the new forks only, the existing task keeps running"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    w5_cg_cleanup
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
