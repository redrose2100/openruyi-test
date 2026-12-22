#!/usr/bin/bash

# Copyright (c) 2026. openRuyi contributors. ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY, OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.

# #############################################
# @Author    :   openruyi-autotest
# @Contact   :   openruyi@osssc.ac.cn
# @Date      :   2026-12-21
# @License   :   Mulan PSL v2
# @Desc      :   Kernel hardening: kernel.kptr_restrict is at least 1 so kernel pointers are hidden from unprivileged readers
# @TC        :   TC-SEC-KH-01
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60

TEST_DIR="/tmp/sec_kernel_hardening_01_kptr_restrict"
SYSCTL_KEY="kernel.kptr_restrict"
EXPECTED="1"
COMPARE_OP="-ge"
EXPECT_DESC="at least 1"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    timeout 10 sysctl -n "${SYSCTL_KEY}" >"${TEST_DIR}/value" 2>"${TEST_DIR}/sysctl.err"
    read_rc=$?
    if [ "${read_rc}" -ne 0 ]; then
        LOG_ERROR "Precondition failed: sysctl key ${SYSCTL_KEY} is not readable (rc=${read_rc}): $(timeout 10 cat "${TEST_DIR}/sysctl.err")"
        exit 1
    fi

    current=$(timeout 10 tr -d '[:space:]' <"${TEST_DIR}/value")
    printf 'object=%s expected %s actual=%s\n' "${SYSCTL_KEY}" "${EXPECT_DESC}" "${current}" >"${TEST_DIR}/evidence.log"
    test "${current}" "${COMPARE_OP}" "${EXPECTED}" 2>>"${TEST_DIR}/evidence.log"
    result=$?
    # [INDUSTRY-GAP] 基线未达（期望 ${EXPECT_DESC}），上游/同代发行版默认也未收紧；
    # 保持红作为回归驱动，不降级成 LOG_WARN 放行——降级后 CHECK_RESULT 只在
    # result==0 时被调用，断言恒真，本检查点等于不存在。
    if [ "${result}" -ne 0 ]; then
        timeout 10 cat "${TEST_DIR}/evidence.log"
    fi
    CHECK_RESULT "${result}" 0 0 "object=${SYSCTL_KEY} expected ${EXPECT_DESC} actual '${current}'" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
