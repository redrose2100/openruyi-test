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
# @Desc      :   Security test: auditd is running (systemctl is-active), and the failure message carries /proc/cmdline to tell audit=0 apart from a broken unit
# @TC        :   TC-SEC-AI-02
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=180

TEST_DIR="/tmp/sec_audit_integrity_02_auditd_running"

# 判据只有一条：`systemctl is-active auditd` 必须为 active。
# 本环境镜像 cmdline 常带 `audit=0`（设计文档 §9 环境前置缺口），此时 auditd 起不来，
# 本用例判红是**预期**行为；失败消息必须打印 /proc/cmdline 原文，才能把"镜像引导
# 参数关了审计"和"手写脚本起不来服务"分开。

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

    if ! command -v systemctl >/dev/null 2>&1; then
        LOG_ERROR "前置缺失: systemctl 不存在 (期望 systemd 镜像提供 systemctl, 实测 command -v systemctl 为空); cmdline: ${cmdline}"
        exit 1
    fi
    if ! command -v auditctl >/dev/null 2>&1; then
        install_rc=0
        (DNF_INSTALL "audit") || install_rc=$?
        LOG_INFO "DNF_INSTALL audit rc=${install_rc} (缺 auditctl, 仅用于采集证据)"
    fi

    active_state=$(timeout 30 systemctl is-active auditd 2>/dev/null)
    unit_state=$(timeout 30 systemctl show -p LoadState,ActiveState,SubState auditd 2>/dev/null | tr '\n' ' ')
    LOG_INFO "systemctl is-active auditd='${active_state:-<empty>}'; systemctl show: ${unit_state}"

    if [ "${active_state}" != "active" ]; then
        audit_status=$(timeout 30 auditctl -s 2>&1 | tr '\n' ';' | head -c 300)
        LOG_ERROR "auditd 未运行: is-active='${active_state:-<empty>}' (期望 active); cmdline: ${cmdline}; auditctl -s: '${audit_status}'; status: $(timeout 30 systemctl status auditd --no-pager 2>&1 | head -n 8 | tr '\n' '|' | head -c 600)"
    fi

    printf 'is-active=%s unit=%s cmdline=%s\n' "${active_state:-<empty>}" "${unit_state}" "${cmdline}" >"${TEST_DIR}/verdict.txt"
    timeout 10 cat "${TEST_DIR}/verdict.txt"

    [ "${active_state}" = "active" ]
    result=$?
    CHECK_RESULT "${result}" 0 0 "object=auditd 运行状态 expected systemctl is-active auditd = active actual '${active_state:-<empty>}' (LoadState/SubState: ${unit_state}); cmdline: ${cmdline}" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
