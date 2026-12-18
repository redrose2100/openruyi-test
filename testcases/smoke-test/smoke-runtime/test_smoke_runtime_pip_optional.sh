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
# @Desc      :   Smoke test: pip is usable when packaged (optional component)
# @TC        :   TC-SMOKE-RUNTIME-02
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_runtime_pip_optional"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    if ! command -v pip3 >/dev/null 2>&1 && ! python3 -m pip --version >/dev/null 2>&1; then
        LOG_INFO "[skip-optional] pip not packaged"
        exit 0
    fi
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    python3 -m pip --version >"${TEST_DIR}/pip.log" 2>"${TEST_DIR}/pip.err"
    pip_rc=$?
    version_line=$(head -n 1 "${TEST_DIR}/pip.log")
    version=$(printf '%s\n' "${version_line}" | grep -oE '^pip [0-9]+\.[0-9]+' | awk '{print $2}')

    test "${pip_rc}" -eq 0 && test -n "${version}"
    CHECK_RESULT $? 0 0 "pip 应可用并报告版本号, 实际: rc=${pip_rc} line='${version_line}' version='${version}' stderr='$(cat "${TEST_DIR}/pip.err")'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
