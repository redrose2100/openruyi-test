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
# @Desc   : sched-oom 18: cpuset.cpus narrows the affinity of every task in the cgroup
# @TC     : TC-FT-SCHED-18

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_sched.sh"

EXECUTE_T=120
TEST_DIR="/tmp/ft_w5_sched_18"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    w5_cg_up ft_w5_sched_18 cpuset
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    first_cpu=$(sed -n 's/^Cpus_allowed_list:[[:space:]]*//p' /proc/self/status 2>/dev/null | cut -d, -f1 | cut -d- -f1)
    first_mem=$(sed -n 's/^Mems_allowed_list:[[:space:]]*//p' /proc/self/status 2>/dev/null | cut -d, -f1 | cut -d- -f1)
    if [ -z "${first_cpu}" ] || [ -z "${first_mem}" ]; then
        LOG_ERROR "Precondition failed: cannot read Cpus_allowed_list/Mems_allowed_list from /proc/self/status ('$(grep -E 'Cpus_allowed_list|Mems_allowed_list' /proc/self/status 2>&1 | tr '\n' '|')')"
        exit 1
    fi
    printf '%s\n' "${first_mem}" >"${W5_CG}/cpuset.mems" 2>"${TEST_DIR}/mems.err"
    mems_rc=$?
    printf '%s\n' "${first_cpu}" >"${W5_CG}/cpuset.cpus" 2>"${TEST_DIR}/cpus.err"
    cpus_rc=$?
    w5_cg_spawn "${W5_CG}" "${TEST_DIR}/task.log" sleep 30
    task=${W5_PID}
    sleep 1
    allowed=$(w5_status_field "${task}" "Cpus_allowed_list")
    effective=$(cat "${W5_CG}/cpuset.cpus.effective" 2>/dev/null)
    LOG_INFO "cpus_rc=${cpus_rc} mems_rc=${mems_rc} requested_cpu='${first_cpu}' effective='${effective}' task=${task} allowed='${allowed:-<none>}' cpus_err='$(w5_evidence "${TEST_DIR}/cpus.err")'"

    assert_eq "cpus_rc=${cpus_rc} effective='${effective:-<none>}' task_allowed='${allowed:-<none>}'" \
        "cpus_rc=0 effective='${first_cpu}' task_allowed='${first_cpu}'" \
        "cpuset.cpus must bind the cgroup to one CPU and the task must inherit exactly that set"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    w5_cg_cleanup
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
