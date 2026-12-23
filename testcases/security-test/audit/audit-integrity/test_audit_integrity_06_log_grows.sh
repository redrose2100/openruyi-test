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
# @Desc      :   Security test: /var/log/audit/audit.log exists and grows after one audited action
# @TC        :   TC-SEC-AI-06
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=240

TEST_DIR="/tmp/sec_audit_integrity_06_log_grows"
AUDIT_LOG="/var/log/audit/audit.log"
PROBE_FILE="${TEST_DIR}/probe_target"
RULE_KEY="sec_audit_integrity_06_probe"

# 判据：审计日志存在，并且一次受审计动作之后文件变大（字节数增加）。
# 触发方式按优先级取：
#   1) 现场挂一条针对本用例临时文件的 watch 规则并写它 —— 最贴近"受审计动作"；
#   2) 规则不可变（auditctl -s enabled=2）时挂不上，改为重启 auditd：审计守护
#      进程自身的 DAEMON_START 会写进 audit.log，同样证明落盘链路活着。
# 读取的是 /var/log/audit/audit.log 的字节数变化，不 grep 任何配置文本。
# 探针规则与 auditd 起停都在 post_test 还原；本用例不改 /var/log/audit 下任何文件。

PRIOR_AUDITD_STATE="unrecorded"
add_rule_done=0

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    printf 'audit log growth probe\n' >"${PROBE_FILE}"
    LOG_INFO "End to prepare the test environment."
}

function current_size() {
    timeout 10 stat -c '%s' "${AUDIT_LOG}" 2>/dev/null
}

function wait_growth() {
    local before=$1 attempt=1 after
    while [ "${attempt}" -le 20 ]; do
        after=$(current_size)
        if [ -n "${after}" ] && [ "${after}" -gt "${before}" ]; then
            printf '%s' "${after}"
            return 0
        fi
        sleep 1
        attempt=$((attempt + 1))
    done
    printf '%s' "${after:-}"
    return 1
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
    if [ ! -e "${AUDIT_LOG}" ]; then
        LOG_ERROR "前置缺失: ${AUDIT_LOG} 不存在 (期望 auditd 配置把日志落盘到该路径, 实测不存在); ls -l /var/log/audit: $(ls -l /var/log/audit 2>&1 | tr '\n' ' ' | head -c 400); cmdline: ${cmdline}"
        exit 1
    fi
    if [ ! -r "${AUDIT_LOG}" ]; then
        LOG_ERROR "前置校验失败: ${AUDIT_LOG} 不可读 (期望 root 可读, 实测 -r 为假); ls -l: $(ls -l "${AUDIT_LOG}" 2>&1 | tr '\n' ' ' | head -c 300); cmdline: ${cmdline}"
        exit 1
    fi

    size_before=$(current_size)
    LOG_INFO "before: ${AUDIT_LOG} size=${size_before} bytes"

    add_rule_done=0
    trigger=""
    if command -v auditctl >/dev/null 2>&1; then
        timeout 30 auditctl -w "${PROBE_FILE}" -p wa -k "${RULE_KEY}" >"${TEST_DIR}/ruleadd.out" 2>"${TEST_DIR}/ruleadd.err"
        add_rc=$?
        LOG_INFO "auditctl -w 探针规则 rc=${add_rc}: $(tr '\n' ' ' <"${TEST_DIR}/ruleadd.out" | head -c 200) $(tr '\n' ' ' <"${TEST_DIR}/ruleadd.err" | head -c 300)"
        if [ "${add_rc}" -eq 0 ]; then
            add_rule_done=1
            trigger="probe-rule:${PROBE_FILE}"
            printf 'append\n' >>"${PROBE_FILE}"
        fi
    fi

    if [ "${add_rule_done}" -eq 0 ]; then
        # 规则不可变或 auditctl 不可用：用 auditd 自身的启动记录制造一次落盘。
        PRIOR_AUDITD_STATE=$(timeout 30 systemctl is-active auditd 2>/dev/null)
        systemctl restart auditd >"${TEST_DIR}/restart.out" 2>"${TEST_DIR}/restart.err"
        restart_rc=$?
        trigger="systemctl restart auditd (rc=${restart_rc})"
        LOG_INFO "探针规则未挂上, 改用重启 auditd 触发落盘: ${trigger}; 启动前状态='${PRIOR_AUDITD_STATE:-<empty>}'"
    fi

    size_after=$(wait_growth "${size_before}")
    LOG_INFO "trigger='${trigger}' size ${size_before} -> ${size_after:-<unreadable>} bytes"
    LOG_INFO "auditd 状态: '$(timeout 30 systemctl is-active auditd 2>/dev/null)' cmdline: ${cmdline}"

    grew=0
    if [ -n "${size_after}" ] && [ "${size_after}" -gt "${size_before}" ]; then
        grew=1
    else
        LOG_ERROR "审计日志未增长: ${AUDIT_LOG} 在 ${trigger} 之后仍为 ${size_after:-<unreadable>} bytes (期望 > ${size_before}); cmdline: ${cmdline}; auditctl -s: $(timeout 30 auditctl -s 2>&1 | tr '\n' ';' | head -c 300)"
    fi

    [ "${grew}" -eq 1 ]
    result=$?
    CHECK_RESULT "${result}" 0 0 "object=${AUDIT_LOG} expected 受审计动作后文件字节数增加 actual before=${size_before} after=${size_after:-<unreadable>} trigger='${trigger}'; cmdline: ${cmdline}" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."

    if [ "${add_rule_done:-0}" -eq 1 ]; then
        timeout 30 auditctl -W -w "${PROBE_FILE}" -p wa -k "${RULE_KEY}" >/dev/null 2>&1
        LOG_INFO "探针规则删除后的引用条数: $(timeout 30 auditctl -l 2>/dev/null | grep -c -F -- "${RULE_KEY}")"
    fi
    if [ "${PRIOR_AUDITD_STATE}" != "unrecorded" ] && [ -n "${PRIOR_AUDITD_STATE}" ] && [ "${PRIOR_AUDITD_STATE}" != "active" ]; then
        timeout 30 systemctl stop auditd >/dev/null 2>&1
        LOG_INFO "auditd 恢复为触发前状态 (触发前='${PRIOR_AUDITD_STATE}', 现在='$(timeout 30 systemctl is-active auditd 2>/dev/null)')"
    fi
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
