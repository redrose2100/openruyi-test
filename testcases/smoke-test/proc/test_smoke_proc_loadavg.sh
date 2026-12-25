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
# @Desc      :   Smoke test: /proc/loadavg is well formed and reports a running task
# @TC        :   TC-SMOKE-PROC-11
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_proc_loadavg"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    cp /proc/loadavg "${TEST_DIR}/loadavg" 2>"${TEST_DIR}/cp.err"
    cp_rc=$?
    fields=$(awk '{print NF}' "${TEST_DIR}/loadavg" 2>/dev/null)
    first=$(awk '{print $1}' "${TEST_DIR}/loadavg" 2>/dev/null)
    # 第 4 列形如 1/169：至少有一个 runnable，否则内核统计本身异常。
    running=$(awk -F'[ /]' '{print $4}' "${TEST_DIR}/loadavg" 2>/dev/null)

    test "${cp_rc}" -eq 0 && test "${fields}" -ge 5 &&
        printf '%s' "${first}" | grep -qE '^[0-9]+(\.[0-9]+)?$' &&
        test "${running:-0}" -ge 1
    CHECK_RESULT $? 0 0 "/proc/loadavg 应有 5 个字段且 runnable 任务数 >= 1, 实际: cp_rc=${cp_rc} fields=${fields} load1='${first}' running='${running}' content='$(cat "${TEST_DIR}/loadavg" 2>/dev/null)' stderr='$(tr '\n' '|' <"${TEST_DIR}/cp.err")'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
