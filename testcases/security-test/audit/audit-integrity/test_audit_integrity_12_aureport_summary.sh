#!/usr/bin/bash

# Copyright (c) 2026. openRuyi contributors. ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY, OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.

# #############################################
# @Author    :   openruyi-autotest
# @Contact   :   openruyi@osssc.ac.cn
# @Date      :   2026-12-23
# @License   :   Mulan PSL v2
# @Desc      :   Security test: aureport --summary runs and its output is machine-parseable (counters extractable), with the three major counts printed
# @TC        :   TC-SEC-AI-12
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=180

TEST_DIR="/tmp/sec_audit_integrity_12_aureport_summary"

# 判据是**可解析性**，不判具体数值（数值随机器历史变化，不可作基线）：
#   * `aureport --summary` 退出码为 0；
#   * 输出里至少 3 行形如 "标题: 整数" 的计数器（可被脚本/报表消费）；
#   * 打印配置变更、登录、失败登录三类计数作为证据。
# 本环境 audit=0 时 aureport 取不到日志，判红是预期；消息里带 /proc/cmdline。

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    cmdline=$(timeout 10 tr -d '\000' < /proc/cmdline 2>/dev/null)
    LOG_INFO "cmdline: ${cmdline}"

    if ! command -v aureport >/dev/null 2>&1; then
        install_rc=0
        (DNF_INSTALL "audit") || install_rc=$?
        LOG_INFO "DNF_INSTALL audit rc=${install_rc} (缺 aureport)"
    fi
    if ! command -v aureport >/dev/null 2>&1; then
        available=$(timeout 60 dnf list --available audit 2>&1 | tr '\n' ' ' | head -c 600)
        LOG_ERROR "前置缺失: aureport 不可用 (期望 DNF_INSTALL audit 后 command -v aureport 有输出, 实测为空); dnf list --available audit 原文: ${available}; cmdline: ${cmdline}"
        exit 1
    fi

    timeout 120 aureport --summary >"${TEST_DIR}/summary.out" 2>"${TEST_DIR}/summary.err"
    report_rc=$?
    counter_lines=$(grep -cE '^[[:space:]]*[^:]+:[[:space:]]*-?[0-9]+[[:space:]]*$' "${TEST_DIR}/summary.out")
    LOG_INFO "aureport --summary rc=${report_rc}, 可解析计数器 ${counter_lines} 行; stderr: $(tr '\n' ' ' <"${TEST_DIR}/summary.err" | head -c 300)"$'\n'"$(head -n 30 "${TEST_DIR}/summary.out")"

    verdict=1
    if [ "${report_rc}" -ne 0 ]; then
        verdict=0
        LOG_ERROR "aureport --summary 未成功: rc=${report_rc} (期望 rc=0); stderr: $(tr '\n' ' ' <"${TEST_DIR}/summary.err" | head -c 400); cmdline: ${cmdline}"
    elif [ "${counter_lines}" -lt 3 ]; then
        verdict=0
        LOG_ERROR "aureport --summary 输出不可解析: 只找到 ${counter_lines} 行 '标题: 整数' (期望 >=3); 输出: $(head -n 10 "${TEST_DIR}/summary.out" | tr '\n' '|' | head -c 500); cmdline: ${cmdline}"
    fi

    config_count=$(grep -iE 'changes in configuration' "${TEST_DIR}/summary.out" | head -n 1 | sed -e 's/.*:[[:space:]]*//')
    login_count=$(grep -iE '^[[:space:]]*Number of logins' "${TEST_DIR}/summary.out" | head -n 1 | sed -e 's/.*:[[:space:]]*//')
    failed_login_count=$(grep -iE 'Failed logins' "${TEST_DIR}/summary.out" | head -n 1 | sed -e 's/.*:[[:space:]]*//')
    LOG_INFO "三类计数: 配置变更=${config_count:-<none>} 登录=${login_count:-<none>} 失败登录=${failed_login_count:-<none>}"
    printf 'rc=%s counters=%s config=%s logins=%s failed_logins=%s\n' "${report_rc}" "${counter_lines}" "${config_count:-<none>}" "${login_count:-<none>}" "${failed_login_count:-<none>}" >"${TEST_DIR}/verdict.txt"
    timeout 10 cat "${TEST_DIR}/verdict.txt"

    [ "${verdict}" -eq 1 ]
    result=$?
    CHECK_RESULT "${result}" 0 0 "object=aureport --summary expected rc=0 且 >=3 行可解析计数器 actual rc=${report_rc} counter_lines=${counter_lines} (配置变更=${config_count:-<none>} 登录=${login_count:-<none>} 失败登录=${failed_login_count:-<none>}); cmdline: ${cmdline}" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
