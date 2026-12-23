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
# @Desc      :   matrix cgroup: pids limit effective
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/matrix_fs.sh"
source "${OET_PATH}/testcases/lib/matrix_cgroup.sh"

EXECUTE_T=180
TEST_DIR="/tmp/ft_matrix_test_cgroup_16_pids_limit_effective"
CG_NAME="ft_matrix_test_cgroup_16_pids_limit_effective"
CG="${CGROUP_ROOT}/${CG_NAME}"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    cgroup_detect_version >/dev/null
    cgroup_require_version 2; cgroup_prepare "${CG_NAME}" pids
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    printf '10\n' >"${CG}/pids.max" 2>"${TEST_DIR}/limit.err"
    limit_rc=$?
    limit=$(cat "${CG}/pids.max" 2>/dev/null)
    cgroup_run "${CG}" bash -c 'for i in $(seq 20); do sleep 3 & done; wait'
    run_rc=$?
    events=$(awk '/^max / {print $2}' "${CG}/pids.events" 2>/dev/null)
    current=$(cat "${CG}/pids.current" 2>/dev/null)
    within="no"
    [ -n "${current}" ] && [ "${current}" -le 10 ] 2>/dev/null && within="yes"
    assert_eq "limit_rc=${limit_rc} pids.max=${limit} pids.current=${current:-<none>} max_events=${events:-<none>} run_rc=${run_rc} within_budget=${within} err='$(matrix_evidence "${TEST_DIR}/limit.err")'" \
        "limit_rc=0 pids.max=10 within_budget=yes" \
        "pids.max must cap the number of tasks inside the cgroup at 10"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    cgroup_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
