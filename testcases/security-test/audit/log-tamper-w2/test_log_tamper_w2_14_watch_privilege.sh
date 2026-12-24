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
# @Desc      :   Security test: audit watches cover privilege configuration (sudoers.d/sshd_config/pam.d)
# @TC        :   TC-SEC-LTW2-14
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/audit/log-tamper-w2/log_tamper_w2_lib.sh"

EXECUTE_T=120
TEST_DIR="/tmp/sec_log_tamper_w2_14_watch_privilege"
RULES_TEXT="${TEST_DIR}/rules.txt"
TARGETS="/etc/sudoers.d /etc/ssh/sshd_config /etc/pam.d"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    ltw2_note_audit_disabled
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    : >"${RULES_TEXT}"
    if ! command -v auditctl >/dev/null 2>&1; then
        install_rc=0
        (DNF_INSTALL "audit") || install_rc=$?
        LOG_INFO "DNF_INSTALL audit rc=${install_rc}"
    fi
    command -v auditctl >/dev/null 2>&1 && timeout 60 auditctl -l 2>/dev/null >>"${RULES_TEXT}" || true
    for f in /etc/audit/audit.rules /etc/audit/rules.d/*.rules; do
        [ -f "${f}" ] && timeout 10 grep -vE '^[[:space:]]*(#|$)' "${f}" >>"${RULES_TEXT}" 2>/dev/null
    done
    total=$(grep -c . "${RULES_TEXT}" 2>/dev/null || true)
    LOG_INFO "规则来源行数 ${total}"

    missing=""
    covered=""
    for target in ${TARGETS}; do
        if grep -qE "^[[:space:]]*-w[[:space:]]+${target}([[:space:]]|$)" "${RULES_TEXT}"; then
            covered="${covered}${target} "
        else
            missing="${missing}${target} "
        fi
    done
    LOG_INFO "已覆盖: ${covered:-<none>}; 缺失: ${missing:-<none>}"

    result=1
    if [ "${total}" -ge 1 ] && [ -z "${missing}" ]; then
        result=0
    fi
    printf 'object=audit-watch-privilege expected=all-3-covered actual_missing=%s covered=%s\n' \
        "${missing:-none}" "${covered:-none}" >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "期望审计规则对 /etc/sudoers.d /etc/ssh/sshd_config /etc/pam.d 都有 -w 监视, 实测缺失: '${missing:-<none>}', 已覆盖: '${covered:-<none>}', 规则来源 ${total} 行; dnf list --available audit 原文: $(timeout 120 dnf list --available audit 2>&1 | tr '\n' ' ' | head -c 300)" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
