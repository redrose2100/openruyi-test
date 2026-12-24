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
# @Desc      :   Security test: auditd rotates or keeps audit logs instead of silently stopping, and max_log_file is at least 8 MiB
# @TC        :   TC-SEC-LTW2-08
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/audit/log-tamper-w2/log_tamper_w2_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/sec_log_tamper_w2_08_audit_rotate"
CONF=/etc/audit/auditd.conf

# 取 auditd.conf 的键值（值可能带行尾注释；键名大小写敏感按 man 页的小写口径）。
function auditd_get() {
    awk -F= -v k="$1" '
        /^[[:space:]]*#/ { next }
        {
            key = $1
            gsub(/[[:space:]]/, "", key)
            if (key == k) {
                v = $2
                sub(/[[:space:]]*#.*$/, "", v)
                gsub(/^[[:space:]]+|[[:space:]]+$/, "", v)
                value = v
            }
        }
        END { print value }
    ' "${CONF}" 2>/dev/null
}

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    ltw2_note_audit_disabled
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    if [ ! -r "${CONF}" ]; then
        LOG_ERROR "前置缺失: ${CONF} 不存在或不可读 (期望 auditd 配置存在); dnf list --available audit 原文: $(timeout 120 dnf list --available audit 2>&1 | tr '\n' ' ' | head -c 300)"
        exit 1
    fi
    action=$(auditd_get max_log_file_action)
    size=$(auditd_get max_log_file)
    LOG_INFO "max_log_file_action='${action:-<unset>}' max_log_file='${size:-<unset>}'"

    action_ok=1
    case "${action}" in
        rotate | keep_logs) action_ok=0 ;;
    esac
    size_ok=1
    case "${size}" in
        '' | *[!0-9]*) ;;
        *) [ "${size}" -ge 8 ] && size_ok=0 ;;
    esac
    result=1
    if [ "${action_ok}" -eq 0 ] && [ "${size_ok}" -eq 0 ]; then
        result=0
    fi
    printf 'object=audit-log-rotation expected=action rotate|keep_logs,size>=8 actual_action=%s actual_size=%s\n' \
        "${action:-unset}" "${size:-unset}" >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "期望 ${CONF} 的 max_log_file_action ∈ {rotate, keep_logs} 且 max_log_file≥8, 实测 action='${action:-<unset>}' size='${size:-<unset>}'" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
