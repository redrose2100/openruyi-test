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
# @Desc   : sched-oom 19: the child inherits ionice class best-effort with priority 7
# @TC     : TC-FT-SCHED-19

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/w5_sched.sh"

EXECUTE_T=120
TEST_DIR="/tmp/ft_w5_sched_19"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    w5_require_tools ionice
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    ionice -c 2 -n 7 bash -c 'sleep 30 & wait' >"${TEST_DIR}/ionice.log" 2>&1 &
    parent=$!
    W5_PIDS+=("${parent}")
    sleep 1
    child=$(w5_child_of "${parent}" | head -n 1)
    if [ -z "${child}" ]; then
        LOG_ERROR "Precondition failed: ionice parent ${parent} has no child (log='$(w5_evidence "${TEST_DIR}/ionice.log")')"
        exit 1
    fi
    W5_PIDS+=("${child}")
    parent_io=$(ionice -p "${parent}" 2>&1 | tr -s ' ' | tr -d '\n')
    child_io=$(ionice -p "${child}" 2>&1 | tr -s ' ' | tr -d '\n')
    LOG_INFO "parent=${parent} ionice='${parent_io}' child=${child} ionice='${child_io}'"

    assert_eq "child_ionice='${child_io}'" \
        "child_ionice='best-effort: prio 7'" \
        "a child forked from an ionice best-effort:7 shell must inherit best-effort: prio 7"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    w5_reap_all
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
