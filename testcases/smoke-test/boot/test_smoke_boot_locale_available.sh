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
# @Desc      :   Smoke test: the C locale is installed and the runtime locale resolves
# @TC        :   TC-SMOKE-BOOT-05
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_boot_locale_available"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    locale -a >"${TEST_DIR}/available.log" 2>&1
    avail_rc=$?
    locale >"${TEST_DIR}/current.log" 2>&1
    current_rc=$?

    test "${avail_rc}" -eq 0 && test "${current_rc}" -eq 0 &&
        grep -qiE '^(C|POSIX)$' "${TEST_DIR}/available.log" &&
        grep -qE '^LANG=' "${TEST_DIR}/current.log"
    CHECK_RESULT $? 0 0 "C locale 应已安装且 LANG 已解析, 实际: locale-a_rc=${avail_rc} locale_rc=${current_rc} available='$(tr '\n' ' ' <"${TEST_DIR}/available.log")' LANG='$(grep -E '^LANG=' "${TEST_DIR}/current.log")'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
