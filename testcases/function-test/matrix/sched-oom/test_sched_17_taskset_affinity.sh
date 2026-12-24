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
# @Desc   : sched-oom 17: taskset -c restricts the task to exactly one CPU

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_sched.sh"

EXECUTE_T=120
TEST_DIR="/tmp/ft_w5_sched_17"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    w5_require_tools taskset
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    first_cpu=$(sed -n 's/^Cpus_allowed_list:[[:space:]]*//p' /proc/self/status 2>/dev/null | cut -d, -f1 | cut -d- -f1)
    if [ -z "${first_cpu}" ]; then
        LOG_ERROR "Precondition failed: cannot read Cpus_allowed_list from /proc/self/status ('$(grep Cpus_allowed_list /proc/self/status 2>&1)')"
        exit 1
    fi
    taskset -c "${first_cpu}" sleep 30 >"${TEST_DIR}/aff.log" 2>&1 &
    pid=$!
    W5_PIDS+=("${pid}")
    sleep 1
    allowed=$(w5_status_field "${pid}" "Cpus_allowed_list")
    taskset_line=$(taskset -pc "${pid}" 2>&1 | tr '\n' '|')
    LOG_INFO "cpu=${first_cpu} pid=${pid} Cpus_allowed_list='${allowed:-<none>}' taskset -pc='${taskset_line}' log='$(w5_evidence "${TEST_DIR}/aff.log")'"

    assert_eq "requested_cpu=${first_cpu} Cpus_allowed_list='${allowed:-<none>}'" \
        "requested_cpu=${first_cpu} Cpus_allowed_list='${first_cpu}'" \
        "taskset -c must restrict the task to exactly the requested CPU in /proc/<pid>/status"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    w5_reap_all
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
