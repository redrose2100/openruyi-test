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
# @Desc      :   matrix cgroup: memory limit effective
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/matrix_fs.sh"
source "${OET_PATH}/testcases/lib/matrix_cgroup.sh"

EXECUTE_T=180
TEST_DIR="/tmp/ft_matrix_test_cgroup_06_memory_limit_effective"
CG_NAME="ft_matrix_test_cgroup_06_memory_limit_effective"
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

    printf '67108864\n' >"${CG}/memory.max" 2>"${TEST_DIR}/limit.err"
    limit_rc=$?
    limit=$(cat "${CG}/memory.max" 2>/dev/null)
    cgroup_spawn "${CG}" python3 -c 'import time; a = bytearray(32 * 1024 * 1024); time.sleep(5)'
    run_rc=0
    current=""
    i=0
    while [ "${i}" -lt 30 ]; do
        current=$(cat "${CG}/memory.current" 2>/dev/null)
        [ -n "${current}" ] && [ "${current}" -gt 0 ] 2>/dev/null && break
        sleep 0.1
        i=$((i + 1))
    done
    kill -KILL "${CGROUP_PID}" >/dev/null 2>&1
    wait "${CGROUP_PID}" >/dev/null 2>&1
    within="no"
    [ -n "${current}" ] && [ "${current}" -gt 0 ] 2>/dev/null && [ "${current}" -le 67108864 ] 2>/dev/null && within="yes"
    assert_eq "limit_rc=${limit_rc} memory.max=${limit} run_rc=${run_rc} memory.current=${current:-<none>} within_budget=${within} log='$(matrix_evidence "${CGROUP_RUN_LOG}")'" \
        "limit_rc=0 memory.max=67108864 run_rc=0 within_budget=yes" \
        "memory.max must account a 32MiB allocation inside the 64MiB limit"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    cgroup_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
