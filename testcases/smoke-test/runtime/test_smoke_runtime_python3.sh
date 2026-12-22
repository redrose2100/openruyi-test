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
# @Desc      :   Smoke test: python3 runs as Python 3 and evaluates expressions
# @TC        :   TC-SMOKE-RUNTIME-01
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_runtime_python3"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    python3 -c 'import sys; print(sys.version_info[0]); print(6 * 7)' >"${TEST_DIR}/python.log" 2>"${TEST_DIR}/python.err"
    python_rc=$?
    major=$(sed -n '1p' "${TEST_DIR}/python.log")
    product=$(sed -n '2p' "${TEST_DIR}/python.log")
    version=$(python3 -V 2>&1 | head -n 1)

    test "${python_rc}" -eq 0 && test "${major}" = "3" && test "${product}" = "42"
    CHECK_RESULT $? 0 0 "python3 应以 major=3 运行并算出 6*7=42, 实际: rc=${python_rc} major='${major}' product='${product}' version='${version}' stderr='$(cat "${TEST_DIR}/python.err")'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
