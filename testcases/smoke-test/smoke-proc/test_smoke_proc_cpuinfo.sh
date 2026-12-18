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
# @Desc      :   Smoke test: /proc/cpuinfo describes the same CPUs as nproc reports
# @TC        :   TC-SMOKE-PROC-09
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_proc_cpuinfo"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    processors=$(grep -c '^processor[[:space:]]*:' /proc/cpuinfo)
    nproc_count=$(nproc 2>"${TEST_DIR}/nproc.err")
    model_lines=$(grep -cE '^(model name|Hardware|Processor)[[:space:]]*:' /proc/cpuinfo)
    flags_lines=$(grep -ciE '^(flags|features)[[:space:]]*:' /proc/cpuinfo)

    test "${nproc_count}" -ge 1 2>/dev/null && test "${processors}" -eq "${nproc_count}" &&
        test "${model_lines}" -ge 1 && test "${flags_lines}" -eq "${processors}"
    CHECK_RESULT $? 0 0 "cpuinfo 的 processor 数应等于 nproc 且每个 CPU 都有型号与特性字段, 实际: processors=${processors} nproc='${nproc_count}' model_lines=${model_lines} flags_lines=${flags_lines} stderr='$(cat "${TEST_DIR}/nproc.err")'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
