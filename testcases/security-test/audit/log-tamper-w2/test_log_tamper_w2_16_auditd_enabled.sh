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
# @Desc      :   Security test: auditd is enabled at boot (systemctl is-enabled auditd), so auditing restarts after reboot
# @TC        :   TC-SEC-LTW2-16
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/audit/log-tamper-w2/log_tamper_w2_lib.sh"

EXECUTE_T=90
TEST_DIR="/tmp/sec_log_tamper_w2_16_auditd_enabled"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    ltw2_note_audit_disabled
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    enabled_state=$(timeout 20 systemctl is-enabled auditd 2>"${TEST_DIR}/enabled.err" | head -n 1 | tr -d '[:space:]')
    active_state=$(timeout 20 systemctl is-active auditd 2>/dev/null | head -n 1 | tr -d '[:space:]')
    LOG_INFO "auditd is-enabled='${enabled_state:-<empty>}' is-active='${active_state:-<empty>}'"

    result=1
    if [ "${enabled_state}" = "enabled" ]; then
        result=0
    fi
    printf 'object=auditd-boot-persistence expected=enabled actual_enabled=%s actual_active=%s\n' \
        "${enabled_state:-empty}" "${active_state:-empty}" >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "期望 auditd 开机自启 (is-enabled=enabled), 实测 is-enabled='${enabled_state:-<empty>}' is-active='${active_state:-<empty>}'; stderr: $(tr '\n' '|' <"${TEST_DIR}/enabled.err" | head -c 300)" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
