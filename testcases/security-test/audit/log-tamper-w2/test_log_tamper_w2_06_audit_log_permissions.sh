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
# @Desc      :   Security test: the audit log is root-owned and inaccessible to other users
# @TC        :   TC-SEC-LTW2-06
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/audit/log-tamper-w2/log_tamper_w2_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/sec_log_tamper_w2_06_audit_log_perm"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    ltw2_note_audit_disabled
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    log_path=""
    for candidate in /var/log/audit/audit.log "$(awk -F= '/^[[:space:]]*log_file[[:space:]]*=/ {gsub(/[[:space:]]/, "", $2); print $2}' /etc/audit/auditd.conf 2>/dev/null)"; do
        if [ -n "${candidate}" ] && [ -f "${candidate}" ]; then
            log_path="${candidate}"
            break
        fi
    done
    LOG_INFO "审计日志路径: '${log_path:-<missing>}'"

    result=1
    if [ -z "${log_path}" ]; then
        LOG_ERROR "找不到审计日志 (期望 /var/log/audit/audit.log 或 auditd.conf 的 log_file 存在, 实测都缺失); auditd 状态: $(timeout 15 systemctl is-active auditd 2>&1 | head -n 1)"
    else
        verdict=$(ltw2_perm_verdict "${log_path}" root "" 007)
        LOG_INFO "权限判定 ${log_path}=${verdict}"
        [ "${verdict}" = "ok" ] && result=0
    fi

    printf 'object=audit-log-permissions expected=root-owned,mode-no-o-bits actual_path=%s\n' \
        "${log_path:-missing}" >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "期望审计日志属主 root 且其他用户无任何权限, 实测路径 '${log_path:-<missing>}' 判定 '${verdict:-<none>}'; auditd=$(timeout 15 systemctl is-active auditd 2>&1 | head -n 1)" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
