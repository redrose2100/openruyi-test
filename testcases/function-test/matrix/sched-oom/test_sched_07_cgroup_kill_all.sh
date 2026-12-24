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
# @Desc   : sched-oom 07: cgroup.kill=1 terminates every task of the cgroup at once
# @TC     : TC-FT-SCHED-07

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_sched.sh"

EXECUTE_T=180
TEST_DIR="/tmp/ft_w5_sched_07"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    w5_cg_up ft_w5_sched_07 pids
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    if [ ! -e "${W5_CG}/cgroup.kill" ]; then
        LOG_ERROR "Precondition failed: ${W5_CG}/cgroup.kill is missing on a cgroup v2 hierarchy (kernel without CONFIG_CGROUP_KILL is a product gap)"
        exit 1
    fi
    pids=""
    for tag in a b c; do
        w5_cg_spawn "${W5_CG}" "${TEST_DIR}/${tag}.log" sleep 60
        pids="${pids} ${W5_PID}"
    done
    sleep 1
    before_alive=0
    for pid in ${pids}; do
        w5_alive "${pid}" && before_alive=$((before_alive + 1))
    done
    printf '1\n' >"${W5_CG}/cgroup.kill"
    wait_tries=50
    while [ "${wait_tries}" -gt 0 ] && [ -s "${W5_CG}/cgroup.procs" ]; do
        sleep 0.1
        wait_tries=$((wait_tries - 1))
    done
    after_alive=0
    for pid in ${pids}; do
        w5_alive "${pid}" && after_alive=$((after_alive + 1))
    done
    left=$(wc -l <"${W5_CG}/cgroup.procs" 2>/dev/null)
    LOG_INFO "pids='${pids}' before_alive=${before_alive} after_alive=${after_alive} cgroup.procs_lines=${left:-<none>}"

    assert_eq "before_alive=${before_alive} after_alive=${after_alive} procs_left=${left:-<none>}" \
        "before_alive=3 after_alive=0 procs_left=0" \
        "writing 1 to cgroup.kill must terminate all three tasks and empty cgroup.procs"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    w5_cg_cleanup
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
