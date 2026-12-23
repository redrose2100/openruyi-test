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
# @Desc      :   Security test: audit rules are immutable at runtime (auditctl -s enabled == 2), so neither rules nor the audit switch can be changed without a reboot
# @TC        :   TC-SEC-LT-05
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=300

TEST_DIR="/tmp/sec_log_tamper_05_audit_immutable"

# `auditctl -s` 的 enabled 取值语义：0=审计关闭，1=开启但规则/开关仍可改，
# 2=锁定（不可变）。只有 2 才能防住"现场把规则删了再动手"的篡改。
#
# 本环境的内核 cmdline 通常带 `audit=0`（见设计文档 §9 环境前置缺口），此时
# enabled 会是 0 或 auditctl 直接失败：该例判红是**预期**行为，失败消息必须带
# /proc/cmdline 原文，便于把手写脚本的问题和镜像配置问题区分开。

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
    LOG_INFO "auditctl -s (rc=${status_rc}): $(tr '\n' ';' <"${TEST_DIR}/status.out") stderr='$(tr '\n' ' ' <"${TEST_DIR}/status.err" | head -c 300)'"
    enabled=$(awk '$1 == "enabled" { print $2 }' "${TEST_DIR}/status.out" | tail -n 1)
    enabled=${enabled:-unreadable}

    if [ "${status_rc}" -ne 0 ]; then
        LOG_ERROR "审计子系统不可用: auditctl -s rc=${status_rc} (期望 rc=0 且 enabled=2); cmdline: ${cmdline}; stderr: $(tr '\n' ' ' <"${TEST_DIR}/status.err" | head -c 300)"
    elif [ "${enabled}" = "0" ]; then
        LOG_ERROR "审计已关闭: auditctl -s enabled=0 (期望 2=不可变); cmdline: ${cmdline} (含 audit=0 即为镜像引导参数问题, 见设计文档 §9)"
    elif [ "${enabled}" = "1" ]; then
        LOG_ERROR "审计规则可变: auditctl -s enabled=1 (期望 2=锁定); cmdline: ${cmdline}"
    fi

    printf 'enabled=%s rc=%s cmdline=%s\n' "${enabled}" "${status_rc}" "${cmdline}" >"${TEST_DIR}/verdict.txt"
    timeout 10 cat "${TEST_DIR}/verdict.txt"

    [ "${status_rc}" -eq 0 ] && [ "${enabled}" = "2" ]
    result=$?
    CHECK_RESULT "${result}" 0 0 "object=auditctl -s 的 enabled expected 2 (规则不可变) actual enabled=${enabled} (auditctl rc=${status_rc}); cmdline: ${cmdline}" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
