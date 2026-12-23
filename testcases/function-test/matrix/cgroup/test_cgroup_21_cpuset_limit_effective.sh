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
# @Desc      :   matrix cgroup: cpuset limit effective
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/matrix_fs.sh"
source "${OET_PATH}/testcases/lib/matrix_cgroup.sh"

EXECUTE_T=180
TEST_DIR="/tmp/ft_matrix_test_cgroup_21_cpuset_limit_effective"
CG_NAME="ft_matrix_test_cgroup_21_cpuset_limit_effective"
CG="${CGROUP_ROOT}/${CG_NAME}"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    cgroup_detect_version >/dev/null
    cgroup_require_version 2; cgroup_prepare "${CG_NAME}" cpuset
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    printf '0\n' >"${CG}/cpuset.cpus" 2>"${TEST_DIR}/limit.err"
    set_rc=$?
    printf '0\n' >"${CG}/cpuset.mems" 2>>"${TEST_DIR}/limit.err"
    mem_rc=$?
    cgroup_run "${CG}" grep Cpus_allowed_list /proc/self/status
    allowed=$(awk '{print $2}' "${CGROUP_RUN_LOG}" 2>/dev/null)
    state="unexpected"
    case "${allowed}" in
    0 | 0-0) state="cpu0-only" ;;
    esac
    assert_eq "set_rc=${set_rc} mem_rc=${mem_rc} allowed='${allowed:-<none>}' state=${state} err='$(matrix_evidence "${TEST_DIR}/limit.err")'" \
        "set_rc=0 mem_rc=0 state=cpu0-only" \
        "a task in a cpuset limited to cpu 0 must see Cpus_allowed_list=0"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    cgroup_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
