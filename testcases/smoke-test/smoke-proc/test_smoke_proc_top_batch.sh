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
# @Desc      :   Smoke test: top in batch mode prints a header and process rows
# @TC        :   TC-SMOKE-PROC-02
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_proc_top_batch"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    top -b -n 1 >"${TEST_DIR}/top.log" 2>"${TEST_DIR}/top.err"
    top_rc=$?
    header=$(grep -cE '^(top - |Tasks:|%Cpu)' "${TEST_DIR}/top.log")
    process_rows=$(awk 'NR > 7 && NF >= 8 && $1 ~ /^[0-9]+$/ {count++} END {print count + 0}' "${TEST_DIR}/top.log")

    test "${top_rc}" -eq 0 && test "${header}" -ge 3 && test "${process_rows}" -ge 5
    CHECK_RESULT $? 0 0 "top -b -n 1 应输出 3 类表头且不少于 5 个进程行, 实际: rc=${top_rc} header=${header} rows=${process_rows} stderr='$(cat "${TEST_DIR}/top.err")'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
