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
# @Desc      :   Smoke test: ldconfig -p lists libc with a resolvable path
# @TC        :   TC-SMOKE-RUNTIME-06
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_runtime_ldconfig"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    ldconfig -p >"${TEST_DIR}/cache.log" 2>"${TEST_DIR}/ldconfig.err"
    ldconfig_rc=$?
    libc_line=$(grep -E 'libc\.so\.6 .*=> /' "${TEST_DIR}/cache.log" | head -n 1)
    libc_path=$(printf '%s' "${libc_line}" | awk -F '=> ' '{print $2}')
    lib_count=$(grep -cE '=> /' "${TEST_DIR}/cache.log")

    test "${ldconfig_rc}" -eq 0 && test -n "${libc_line}" && test -e "${libc_path}" && test "${lib_count}" -ge 20
    CHECK_RESULT $? 0 0 "ldconfig -p 应列出 libc.so.6 且路径存在、缓存条目不少于 20 个, 实际: rc=${ldconfig_rc} libc='${libc_line}' path='${libc_path}' entries=${lib_count} stderr='$(cat "${TEST_DIR}/ldconfig.err")'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
