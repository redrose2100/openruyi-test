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
# @Desc   : sched-oom 08: cpu.weight 100 vs 10000 splits one contended CPU at least 5:1
# @TC     : TC-FT-SCHED-08

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_sched.sh"

EXECUTE_T=240
TEST_DIR="/tmp/ft_w5_sched_08"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    w5_cg_up ft_w5_sched_08a cpu
    CG_A=${W5_CG}
    w5_cg_up ft_w5_sched_08b cpu
    CG_B=${W5_CG}
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    first_cpu=$(sed -n 's/^Cpus_allowed_list:[[:space:]]*//p' /proc/self/status 2>/dev/null | cut -d, -f1 | cut -d- -f1)
    if [ -z "${first_cpu}" ]; then
        LOG_ERROR "Precondition failed: cannot read Cpus_allowed_list from /proc/self/status ('$(grep Cpus_allowed_list /proc/self/status 2>&1)')"
        exit 1
    fi
    w5_require_tools taskset
    printf '100\n' >"${CG_A}/cpu.weight"
    printf '10000\n' >"${CG_B}/cpu.weight"
    w5_cg_spawn "${CG_A}" "${TEST_DIR}/a.log" taskset -c "${first_cpu}" python3 "${W5_PROBE}" burn 3
    pid_a=${W5_PID}
    w5_cg_spawn "${CG_B}" "${TEST_DIR}/b.log" taskset -c "${first_cpu}" python3 "${W5_PROBE}" burn 3
    pid_b=${W5_PID}
    wait "${pid_a}" >/dev/null 2>&1
    wait "${pid_b}" >/dev/null 2>&1
    usage_a=$(w5_cpu_usage_ms "${CG_A}")
    usage_b=$(w5_cpu_usage_ms "${CG_B}")
    lookup="no"
    [ "${usage_a}" -gt 0 ] 2>/dev/null && lookup="yes"
    shot="no"
    [ "${lookup}" = "yes" ] && [ $((usage_b)) -ge $((usage_a * 5)) ] 2>/dev/null && shot="yes"
    LOG_INFO "cpu=${first_cpu} weight_a=$(cat "${CG_A}/cpu.weight") weight_b=$(cat "${CG_B}/cpu.weight") usage_a_ms=${usage_a} usage_b_ms=${usage_b} a_log='$(w5_evidence "${TEST_DIR}/a.log")'"

    assert_eq "cpu_weight_budget=100:10000 usage_a_ms=${lookup} b_at_least_5x_a=${shot}" \
        "cpu_weight_budget=100:10000 usage_a_ms=yes b_at_least_5x_a=yes" \
        "cpu.weight 100 vs 10000 on one contended CPU must give the heavy cgroup at least 5x the cpu time"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    w5_cg_cleanup
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
