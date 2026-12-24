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
# @Desc   : sched-oom 10: a child process inherits the parent's nice value 10
# @TC     : TC-FT-SCHED-10

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_sched.sh"

EXECUTE_T=120
TEST_DIR="/tmp/ft_w5_sched_10"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    nice -n 10 bash -c 'sleep 30 & wait' >"${TEST_DIR}/parent.log" 2>&1 &
    parent=$!
    W5_PIDS+=("${parent}")
    sleep 1
    child=$(w5_child_of "${parent}" | head -n 1)
    if [ -z "${child}" ]; then
        LOG_ERROR "Precondition failed: nice parent ${parent} has no child (parent log='$(w5_evidence "${TEST_DIR}/parent.log")')"
        exit 1
    fi
    W5_PIDS+=("${child}")
    parent_nice=$(w5_nice "${parent}")
    child_nice=$(w5_nice "${child}")
    LOG_INFO "parent=${parent} parent_nice=${parent_nice} child=${child} child_nice=${child_nice}"

    assert_eq "parent_nice=${parent_nice:-<none>} child_nice=${child_nice:-<none>}" \
        "parent_nice=10 child_nice=10" \
        "a child forked from a nice=10 shell must keep nice=10 (POSIX priority inheritance)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    w5_reap_all
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
