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
# @Desc      :   Smoke test: sysctl reads kernel knobs consistent with /proc/sys
# @TC        :   TC-SMOKE-PROC-10
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_proc_sysctl_read"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    sysctl -n kernel.pid_max >"${TEST_DIR}/pid_max.log" 2>"${TEST_DIR}/sysctl.err"
    sysctl_rc=$?
    file_pid_max=$(tr -d '[:space:]' <"/proc/sys/kernel/pid_max")
    sysctl_pid_max=$(tr -d '[:space:]' <"${TEST_DIR}/pid_max.log")
    port_range=$(sysctl -n net.ipv4.ip_local_port_range 2>>"${TEST_DIR}/sysctl.err")
    read -r port_low port_high <<<"${port_range}"

    test "${sysctl_rc}" -eq 0 && test "${sysctl_pid_max}" = "${file_pid_max}" && test "${sysctl_pid_max}" -gt 0 2>/dev/null &&
        test "${port_low}" -gt 0 2>/dev/null && test "${port_high}" -gt "${port_low}" 2>/dev/null && test "${port_high}" -le 65535 2>/dev/null
    CHECK_RESULT $? 0 0 "sysctl 读出的 pid_max 应与 /proc/sys 一致且本地端口范围为递增且在 65535 内, 实际: rc=${sysctl_rc} pid_max='${sysctl_pid_max}'/'${file_pid_max}' port_range='${port_range}' stderr='$(cat "${TEST_DIR}/sysctl.err")'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
