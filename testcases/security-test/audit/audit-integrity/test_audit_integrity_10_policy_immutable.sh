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
# @Desc      :   Security test: loaded rules are immutable at runtime and the declarative policy (audit.rules / rules.d) does not contradict it
# @TC        :   TC-SEC-AI-10
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=180

TEST_DIR="/tmp/sec_audit_integrity_10_policy_immutable"

# 与 log-tamper 第 5 例的分工：那边判"当前是否生效"（运行期 enabled 值本身）；
# 这边判"策略一致性"——运行期必须是 2（锁定），而且如果配置里显式写了 `-e N`，
# N 也必须等于 2。声明与运行期不一致（例如配置写 -e 1 而运行期是 2，或者反过来）
# 说明下一次重启后审计会变成可改的，属于策略漏洞。
# 参考镜像未随包提供 audit-rules 规则集（设计文档 §9 缺口台账），此时没有声明可查，
# 结论完全落在运行期取值上，并在消息里注明"无规则集声明"。

RULE_SOURCES="/etc/audit/audit.rules"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    cmdline=$(timeout 10 tr -d '\000' < /proc/cmdline 2>/dev/null)
    if ! command -v auditctl >/dev/null 2>&1; then
        install_rc=0
        (DNF_INSTALL "audit") || install_rc=$?
        LOG_INFO "DNF_INSTALL audit rc=${install_rc}"
    fi
    if ! command -v auditctl >/dev/null 2>&1; then
        available=$(timeout 60 dnf list --available audit 2>&1 | tr '\n' ' ' | head -c 600)
        LOG_ERROR "前置缺失: auditctl 不可用 (期望 DNF_INSTALL audit 后 command -v auditctl 有输出, 实测为空); dnf list --available audit 原文: ${available}; cmdline: ${cmdline}"
        exit 1
    fi

    timeout 30 auditctl -s >"${TEST_DIR}/status.out" 2>"${TEST_DIR}/status.err"
    status_rc=$?
    runtime_enabled=$(awk '$1 == "enabled" { print $2 }' "${TEST_DIR}/status.out" | tail -n 1)
    runtime_enabled=${runtime_enabled:-unreadable}
    LOG_INFO "运行期 auditctl -s: enabled=${runtime_enabled} (rc=${status_rc}); $(tr '\n' ';' <"${TEST_DIR}/status.out" | head -c 300)"

    : >"${TEST_DIR}/declared.list"
    for conf in ${RULE_SOURCES} /etc/audit/rules.d/*.rules; do
        [ -f "${conf}" ] || continue
        timeout 20 grep -hE '^[[:space:]]*-e[[:space:]]+[0-9]+' "${conf}" 2>/dev/null |
            sed -e "s|^|${conf}:|" >>"${TEST_DIR}/declared.list"
    done
    declared_count=$(grep -c . "${TEST_DIR}/declared.list")
    declared_values=$(grep -oE '\-e[[:space:]]+[0-9]+' "${TEST_DIR}/declared.list" | awk '{print $2}' | sort -u | tr '\n' ' ')
    LOG_INFO "配置里的不可变声明 ${declared_count} 行: $(head -n 5 "${TEST_DIR}/declared.list" | tr '\n' '|'); 声明取值: ${declared_values:-<none>}"

    verdict=1
    if [ "${status_rc}" -ne 0 ] || [ "${runtime_enabled}" != "2" ]; then
        verdict=0
        LOG_ERROR "运行期规则不可变未生效: auditctl -s enabled=${runtime_enabled} (期望 2), rc=${status_rc}; cmdline: ${cmdline}; stderr: $(tr '\n' ' ' <"${TEST_DIR}/status.err" | head -c 300)"
    fi
    if [ "${declared_count}" -gt 0 ]; then
        bad_decl=$(printf '%s\n' ${declared_values} | grep -vE '^2$' | tr '\n' ' ')
        if [ -n "${bad_decl}" ]; then
            verdict=0
            LOG_ERROR "策略声明与不可变要求不一致: 配置里的 -e 取值 '${bad_decl}' (期望只有 2); 声明行: $(head -n 5 "${TEST_DIR}/declared.list" | tr '\n' '|' | head -c 400)"
        fi
    else
        LOG_INFO "配置里没有 -e 声明 (参考镜像未随包提供 audit-rules 规则集, 见设计文档 §9), 结论按运行期取值判定"
    fi

    [ "${verdict}" -eq 1 ]
    result=$?
    CHECK_RESULT "${result}" 0 0 "object=审计规则不可变的策略一致性 expected 运行期 enabled=2 且配置声明的 -e 也只为 2 actual runtime_enabled=${runtime_enabled} 声明取值='${declared_values:-<none>}' 声明行数=${declared_count}; cmdline: ${cmdline}" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
