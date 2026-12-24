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
# @Date      :   2026-12-24
# @License   :   Mulan PSL v2
# @Desc      :   Security test: the audit backlog is large enough (backlog_limit >= 8192) to avoid event loss under bursts
# @TC        :   TC-SEC-LTW2-15
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/audit/log-tamper-w2/log_tamper_w2_lib.sh"

EXECUTE_T=120
TEST_DIR="/tmp/sec_log_tamper_w2_15_backlog"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    ltw2_note_audit_disabled
    if ! command -v auditctl >/dev/null 2>&1; then
        install_rc=0
        (DNF_INSTALL "audit") || install_rc=$?
        LOG_INFO "DNF_INSTALL audit rc=${install_rc}"
    fi
    if ! command -v auditctl >/dev/null 2>&1; then
        LOG_ERROR "前置缺失: auditctl 不可用; dnf list --available audit 原文: $(timeout 120 dnf list --available audit 2>&1 | tr '\n' ' ' | head -c 300)"
        exit 1
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    timeout 30 auditctl -s >"${TEST_DIR}/status" 2>"${TEST_DIR}/status.err"
    rc=$?
    backlog=$(awk '$1=="backlog_limit" {print $2}' "${TEST_DIR}/status" 2>/dev/null)
    lost=$(awk '$1=="lost" {print $2}' "${TEST_DIR}/status" 2>/dev/null)
    LOG_INFO "auditctl -s rc=${rc} backlog_limit='${backlog:-<none>}' lost='${lost:-<none>}'"

    result=1
    case "${backlog}" in
        '' | *[!0-9]*) ;;
        *) [ "${backlog}" -ge 8192 ] && result=0 ;;
    esac
    printf 'object=audit-backlog-limit expected=>=8192 actual=%s rc=%s\n' \
        "${backlog:-none}" "${rc}" >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "期望审计 backlog_limit≥8192, 实测 '${backlog:-<none>}' (rc=${rc}, lost='${lost:-<none>}'); stderr: $(tr '\n' '|' <"${TEST_DIR}/status.err" | head -c 300)" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
