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
# @Date      :   2026-12-26
# @License   :   Mulan PSL v2
# @Desc      :   Smoke test: systemd-analyze verify accepts the shipped sshd unit
# @TC        :   TC-SMOKE-SERVICE-14
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_service_analyze_verify"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    unit_path=$(systemctl show -p FragmentPath sshd 2>/dev/null | sed 's/^FragmentPath=//')
    # FragmentPath 为空说明 unit 不存在；这属于安装缺失，判红而不是跳过。
    verify_rc=1
    if [ -n "${unit_path}" ] && [ -f "${unit_path}" ]; then
        systemd-analyze verify "${unit_path}" >"${TEST_DIR}/verify.log" 2>&1
        verify_rc=$?
    fi

    test "${verify_rc}" -eq 0
    CHECK_RESULT $? 0 0 "sshd unit 应通过 systemd-analyze verify, 实际: fragment_path='${unit_path}' verify_rc=${verify_rc} output='$(head -10 "${TEST_DIR}/verify.log" 2>/dev/null | tr '\n' '|')'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
