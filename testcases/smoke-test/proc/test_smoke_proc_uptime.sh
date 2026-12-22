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
# @Desc      :   Smoke test: uptime reports a plausible uptime and load average
# @TC        :   TC-SMOKE-PROC-04
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_proc_uptime"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    uptime >"${TEST_DIR}/uptime.log" 2>"${TEST_DIR}/uptime.err"
    uptime_rc=$?
    proc_uptime=$(awk '{print int($1)}' /proc/uptime)
    # 只取 "load average:" 之后逗号分隔的三个负载值。/proc/loadavg 的第 4 列是
    # running/total 进程数（形如 1/169），不是负载，不能混入校验。
    load_fields=$(sed -n 's/.*load average[s]*:[[:space:]]*//p' "${TEST_DIR}/uptime.log" | tr ',' ' ')
    load_count=$(printf '%s\n' "${load_fields}" | awk '{print NF}')
    loads=$(printf '%s\n' "${load_fields}" | awk '{print $1, $2, $3}')
    invalid_loads=$(printf '%s\n' "${load_fields}" | awk '{for (i = 1; i <= NF; i++) if ($i !~ /^[0-9]+(\.[0-9]+)?$/) bad++} END {print bad + 0}')

    test "${uptime_rc}" -eq 0 && test "${load_count}" -eq 3 &&
        test "${proc_uptime}" -gt 60 2>/dev/null && test "${invalid_loads}" -eq 0
    CHECK_RESULT $? 0 0 "uptime 应报告三个数值负载且系统已运行超过 60 秒, 实际: rc=${uptime_rc} /proc/uptime=${proc_uptime}s load_count=${load_count} loads='${loads}' invalid_loads=${invalid_loads} output='$(cat "${TEST_DIR}/uptime.log")' stderr='$(cat "${TEST_DIR}/uptime.err")'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
