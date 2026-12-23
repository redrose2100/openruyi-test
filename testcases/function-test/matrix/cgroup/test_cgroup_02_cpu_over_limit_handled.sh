#!/usr/bin/bash

# Copyright (c) 2026. openRuyi contributors. ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.

# #############################################
# @Author    :   openruyi-autotest
# @Contact   :   openruyi@osssc.ac.cn
# @Date      :   2026-12-23
# @License   :   Mulan PSL v2
# @Desc      :   matrix cgroup: cpu over limit handled
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/matrix_fs.sh"
source "${OET_PATH}/testcases/lib/matrix_cgroup.sh"

EXECUTE_T=300
TEST_DIR="/tmp/ft_matrix_test_cgroup_02_cpu_over_limit_handled"
CG_NAME="ft_matrix_test_cgroup_02_cpu_over_limit_handled"
CG="${CGROUP_ROOT}/${CG_NAME}"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    cgroup_detect_version >/dev/null
    cgroup_require_version 2; cgroup_prepare "${CG_NAME}" cpu
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    printf '1000 100000\n' >"${CG}/cpu.max" 2>"${TEST_DIR}/limit.err"
    limit_rc=$?
    cgroup_spawn "${CG}" bash -c 'while :; do :; done'
    sleep 2
    kill -KILL "${CGROUP_PID}" >/dev/null 2>&1
    wait "${CGROUP_PID}" >/dev/null 2>&1
    throttled=$(awk '/^nr_throttled/ {print $2}' "${CG}/cpu.stat" 2>/dev/null)
    state="not-throttled"
    [ -n "${throttled}" ] && [ "${throttled}" -gt 0 ] 2>/dev/null && state="throttled"
    assert_eq "limit_rc=${limit_rc} nr_throttled=${throttled:-<none>} state=${state} err='$(matrix_evidence "${TEST_DIR}/limit.err")'" \
        "limit_rc=0 state=throttled" \
        "a 1% cpu.max quota must throttle a busy loop instead of letting it run at full speed"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    cgroup_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
