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
# @Desc      :   matrix cgroup: memory hierarchy nested
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/matrix_fs.sh"
source "${OET_PATH}/testcases/lib/matrix_cgroup.sh"

EXECUTE_T=180
TEST_DIR="/tmp/ft_matrix_test_cgroup_08_memory_hierarchy_nested"
CG_NAME="ft_matrix_test_cgroup_08_memory_hierarchy_nested"
CG="${CGROUP_ROOT}/${CG_NAME}"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    cgroup_detect_version >/dev/null
    cgroup_require_version 2; matrix_require_tools python3; cgroup_prepare "${CG_NAME}" memory
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    mkdir -p "${CG}/a/b/c" 2>"${TEST_DIR}/nest.err"
    nest_rc=$?
    for level in "${CG}" "${CG}/a" "${CG}/a/b"; do
        printf '+memory\n' >"${level}/cgroup.subtree_control" 2>>"${TEST_DIR}/nest.err" || true
    done
    leaf_file="${CG}/a/b/c/memory.max"
    leaf_state="absent"
    [ -e "${leaf_file}" ] && leaf_state="present"
    cgroup_spawn "${CG}/a/b/c" sleep 5
    sleep 1
    proc_path=$(grep -m 1 '' "/proc/${CGROUP_PID}/cgroup" 2>/dev/null)
    kill -KILL "${CGROUP_PID}" >/dev/null 2>&1
    wait "${CGROUP_PID}" >/dev/null 2>&1
    path_state="missed"
    case "${proc_path}" in
    *"/${CG_NAME}/a/b/c"*) path_state="nested" ;;
    esac
    assert_eq "nest_rc=${nest_rc} leaf_file=${leaf_file} leaf=${leaf_state} cgroup_line='${proc_path:-<none>}' path=${path_state} err='$(matrix_evidence "${TEST_DIR}/nest.err")'" \
        "nest_rc=0 leaf=present path=nested" \
        "a three-level cgroup hierarchy must carry the memory controller to the leaf and place the task there"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    cgroup_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
