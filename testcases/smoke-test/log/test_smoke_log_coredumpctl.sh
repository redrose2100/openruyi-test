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
# @Desc      :   Smoke test: coredumpctl is available and core_pattern is recorded
# @TC        :   TC-SMOKE-LOG-11
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_log_coredumpctl"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    coredumpctl --version >"${TEST_DIR}/version.log" 2>"${TEST_DIR}/version.err"
    coredumpctl_rc=$?
    core_pattern=$(cat /proc/sys/kernel/core_pattern 2>/dev/null)
    # core_pattern 只记录不判红：不同发行版默认处理器不同（systemd-coredump / core / 管道），
    # 判红会误伤，但"崩了能在哪找到"必须可见。
    LOG_INFO "kernel.core_pattern=${core_pattern}"

    test "${coredumpctl_rc}" -eq 0
    CHECK_RESULT $? 0 0 "coredumpctl 应可执行(coredumpctl --version rc=0), 实际: rc=${coredumpctl_rc} core_pattern='${core_pattern}' stderr='$(tr '\n' '|' <"${TEST_DIR}/version.err")'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
