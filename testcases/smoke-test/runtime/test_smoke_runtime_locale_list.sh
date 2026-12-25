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
# @Desc      :   Smoke test: locale -a lists C and at least one UTF-8 locale
# @TC        :   TC-SMOKE-RUNTIME-13
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_runtime_locale_list"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    locale -a >"${TEST_DIR}/locale.log" 2>"${TEST_DIR}/locale.err"
    locale_rc=$?
    has_c=$(grep -cxE 'C|POSIX' "${TEST_DIR}/locale.log")
    has_utf8=$(grep -ciE '^(C|en_US|zh_CN)\.(utf8|UTF-8)$' "${TEST_DIR}/locale.log")

    test "${locale_rc}" -eq 0 && test "${has_c}" -ge 1 && test "${has_utf8}" -ge 1
    CHECK_RESULT $? 0 0 "locale -a 应含 C/POSIX 与至少一个 UTF-8 locale, 实际: rc=${locale_rc} c_hits=${has_c} utf8_hits=${has_utf8} list='$(tr '\n' '|' <"${TEST_DIR}/locale.log")' stderr='$(tr '\n' '|' <"${TEST_DIR}/locale.err")'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
