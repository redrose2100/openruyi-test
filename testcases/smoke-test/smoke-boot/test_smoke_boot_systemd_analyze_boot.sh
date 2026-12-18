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
# @Desc      :   Smoke test: systemd-analyze reports this boot startup time
# @TC        :   TC-SMOKE-BOOT-10
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_boot_systemd_analyze_boot"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    analysis=$(systemd-analyze 2>"${TEST_DIR}/analyze.err")
    analyze_rc=$?
    boot_blame=$(systemd-analyze blame 2>/dev/null | head -n 1)

    test "${analyze_rc}" -eq 0 && printf '%s\n' "${analysis}" | grep -qE 'Startup finished in ([0-9]+(\.[0-9]+)?(us|ms|s|min|h))'
    CHECK_RESULT $? 0 0 "systemd-analyze 应报告本次启动耗时, 实际: rc=${analyze_rc} output='${analysis}' stderr='$(cat "${TEST_DIR}/analyze.err")' blame_head='${boot_blame}'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
