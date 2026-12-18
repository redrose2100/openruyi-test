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
# @Desc      :   Smoke test: dnf prints its version banner with a parseable version
# @TC        :   TC-SMOKE-PKG-01
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_pkg_dnf_version"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    dnf --version >"${TEST_DIR}/version.log" 2>"${TEST_DIR}/version.err"
    dnf_rc=$?
    version_line=$(head -n 1 "${TEST_DIR}/version.log")
    version=$(printf '%s\n' "${version_line}" | grep -oE '[0-9]+\.[0-9]+(\.[0-9]+)?"?' | head -n 1 | tr -d '"')

    test "${dnf_rc}" -eq 0 && test -n "${version}" && printf '%s\n' "${version}" | grep -qE '^[0-9]+\.[0-9]+'
    CHECK_RESULT $? 0 0 "dnf --version 应输出版本号, 实际: rc=${dnf_rc} line='${version_line}' version='${version}' stderr='$(cat "${TEST_DIR}/version.err")'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
