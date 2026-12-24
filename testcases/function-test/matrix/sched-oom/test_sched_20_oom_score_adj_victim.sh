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
# @Desc   : sched-oom 20: oom_score_adj decides the victim, the -1000 task survives
# @TC     : TC-FT-SCHED-20

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_sched.sh"

EXECUTE_T=240
TEST_DIR="/tmp/ft_w5_sched_20"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    w5_cg_up ft_w5_sched_20 memory
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    printf '0\n' >"${W5_CG}/memory.oom.group"
    printf '80M\n' >"${W5_CG}/memory.max"
    w5_cg_spawn "${W5_CG}" "${TEST_DIR}/protected.log" bash -c "sleep 1; exec python3 '${W5_PROBE}' alloc $((48 * 1024 * 1024)) 30"
    protected=${W5_PID}
    printf '%s\n' -1000 >"/proc/${protected}/oom_score_adj" 2>"${TEST_DIR}/adj_protected.err"
    w5_cg_spawn "${W5_CG}" "${TEST_DIR}/victim.log" bash -c "sleep 1; exec python3 '${W5_PROBE}' alloc $((48 * 1024 * 1024)) 30"
    victim=${W5_PID}
    printf '%s\n' 1000 >"/proc/${victim}/oom_score_adj" 2>"${TEST_DIR}/adj_victim.err"
    adj_protected=$(cat "/proc/${protected}/oom_score_adj" 2>/dev/null)
    adj_victim=$(cat "/proc/${victim}/oom_score_adj" 2>/dev/null)
    w5_wait_grep '^oom_kill [1-9]' "${W5_CG}/memory.events" 200
    oom_kill=$(w5_mem_event oom_kill)
    sleep 1
    protected_alive="no"
    w5_alive "${protected}" && protected_alive="yes"
    victim_alive="no"
    w5_alive "${victim}" && victim_alive="yes"
    LOG_INFO "adj_protected=${adj_protected:-<none>} adj_victim=${adj_victim:-<none>} oom_kill=${oom_kill:-<none>} protected_alive=${protected_alive} victim_alive=${victim_alive} victim_log='$(w5_evidence "${TEST_DIR}/victim.log")'"

    assert_eq "adj_protected=${adj_protected:-<none>} adj_victim=${adj_victim:-<none>} protected_alive=${protected_alive} victim_alive=${victim_alive}" \
        "adj_protected=-1000 adj_victim=1000 protected_alive=yes victim_alive=no" \
        "OOM must pick the task with oom_score_adj=1000 and spare the one with -1000"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    w5_cg_cleanup
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
