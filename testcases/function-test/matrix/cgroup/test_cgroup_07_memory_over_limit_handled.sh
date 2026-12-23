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
# @Desc      :   matrix cgroup: memory over limit handled
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/matrix_fs.sh"
source "${OET_PATH}/testcases/lib/matrix_cgroup.sh"

EXECUTE_T=300
TEST_DIR="/tmp/ft_matrix_test_cgroup_07_memory_over_limit_handled"
CG_NAME="ft_matrix_test_cgroup_07_memory_over_limit_handled"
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

    printf '16777216\n' >"${CG}/memory.max" 2>"${TEST_DIR}/limit.err"
    limit_rc=$?
    cgroup_run "${CG}" python3 -c 'a = bytearray(64 * 1024 * 1024); print(len(a))'
    run_rc=$?
    oom=$(awk '/^oom_kill / {print $2}' "${CG}/memory.events" 2>/dev/null)
    state="not-killed"
    [ "${run_rc}" -ne 0 ] && [ -n "${oom}" ] && [ "${oom}" -gt 0 ] 2>/dev/null && state="killed"
    assert_eq "limit_rc=${limit_rc} run_rc=${run_rc} oom_kill=${oom:-<none>} state=${state} log='$(matrix_evidence "${CGROUP_RUN_LOG}")'" \
        "limit_rc=0 state=killed" \
        "a 64MiB allocation inside a 16MiB memory.max must be OOM-killed and counted in memory.events"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    cgroup_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
