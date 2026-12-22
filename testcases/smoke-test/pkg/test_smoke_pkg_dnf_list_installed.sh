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
# @Desc      :   Smoke test: dnf list --installed reports the rpm database version
# @TC        :   TC-SMOKE-PKG-10
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_pkg_dnf_list_installed"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    dnf list --installed bash >"${TEST_DIR}/list.log" 2>"${TEST_DIR}/list.err"
    list_rc=$?
    rpm_version=$(rpm -q --qf '%{VERSION}-%{RELEASE}\n' bash 2>/dev/null | head -n 1)
    matches=$(grep -c "bash.*${rpm_version}" "${TEST_DIR}/list.log")
    bash_lines=$(grep -cE '^bash[.-]' "${TEST_DIR}/list.log")

    test "${list_rc}" -eq 0 && test -n "${rpm_version}" && test "${bash_lines}" -ge 1 && test "${matches}" -ge 1
    CHECK_RESULT $? 0 0 "dnf list --installed 应列出版本为 ${rpm_version} 的 bash, 实际: rc=${list_rc} rpm_version='${rpm_version}' lines=${bash_lines} matches=${matches} output='$(head -n 3 "${TEST_DIR}/list.log" | tr '\n' '|')' stderr='$(cat "${TEST_DIR}/list.err")'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
