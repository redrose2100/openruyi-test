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
# @Date      :   2026-12-18
# @License   :   Mulan PSL v2
# @Desc      :   Smoke test: ldd resolves libc for a dynamically linked binary
# @TC        :   TC-SMOKE-RUNTIME-05
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_runtime_ldd"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    ldd /bin/bash >"${TEST_DIR}/ldd.log" 2>"${TEST_DIR}/ldd.err"
    ldd_rc=$?
    libc_line=$(grep -E 'libc\.so[.0-9]* => /' "${TEST_DIR}/ldd.log" | head -n 1)
    libc_path=$(printf '%s' "${libc_line}" | awk '{print $3}')
    unresolved=$(grep -c 'not found' "${TEST_DIR}/ldd.log")

    test "${ldd_rc}" -eq 0 && test -n "${libc_line}" && test -f "${libc_path}" && test "${unresolved}" -eq 0
    CHECK_RESULT $? 0 0 "ldd /bin/bash 应解析到存在的 libc 且无 not found, 实际: rc=${ldd_rc} libc='${libc_line}' path='${libc_path}' unresolved=${unresolved} stderr='$(cat "${TEST_DIR}/ldd.err")'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
