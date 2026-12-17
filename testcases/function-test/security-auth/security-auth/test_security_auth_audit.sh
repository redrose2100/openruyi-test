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
# @Date      :   2026-12-17
# @License   :   Mulan PSL v2
# @Desc      :   audit rules, event records and rule persistence
# @TC        :   TC-TR-0013-05
# @Upstream  :   testcases/functional/security-auth/TC-TR-0013-05.md
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

TEST_DIR="/tmp/oe_test_security_auth_audit"
RULE_FILE="/etc/audit/rules.d/99-audit-test.rules"
AUDIT_LOG="/var/log/audit/audit.log"
SSH_OPTS="-o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=10"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    DNF_INSTALL "audit openssh-server openssh-clients sshpass"
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    if [ "$(id -u)" -ne 0 ]; then
        LOG_WARN "skip: root is required for audit rules"
        exit 255
    fi
    if grep -q "audit=0" /proc/cmdline; then
        LOG_WARN "skip: kernel audit is disabled by audit=0 on the command line"
        exit 255
    fi
    systemctl start auditd >"${TEST_DIR}/auditd-start.log" 2>&1
    if [ "$(systemctl is-active auditd 2>/dev/null)" != "active" ]; then
        LOG_WARN "skip: auditd is not running: $(cat "${TEST_DIR}/auditd-start.log")"
        exit 255
    fi
    auditctl -D >/dev/null 2>&1
    if [ -d /etc/audit/rules.d ]; then
        touch "${TEST_DIR}/rules_dir_existed"
    else
        mkdir -p /etc/audit/rules.d
        touch "${TEST_DIR}/rules_dir_created"
    fi
    systemctl start sshd >/dev/null 2>&1
    grep -E "^openruyi:" /etc/shadow >"${TEST_DIR}/shadow.bak"
    echo "openruyi:AuditRuyi@123" | chpasswd
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    # Expected result 1a: the kernel command line has no audit=0.
    ! grep -q "audit=0" /proc/cmdline
    CHECK_RESULT $? 0 0 "kernel command line contains audit=0"

    # Expected result 1b: auditd is running.
    test "$(systemctl is-active auditd 2>/dev/null)" = "active"
    CHECK_RESULT $? 0 0 "auditd is not active"

    # Expected result 1c: audit is enabled, lost is 0 and backlog is below its limit.
    audit_status=$(auditctl -s 2>&1)
    enabled_value=$(printf '%s\n' "${audit_status}" | awk '/^enabled/ {print $2}')
    lost_value=$(printf '%s\n' "${audit_status}" | awk '/^lost/ {print $2}')
    backlog_value=$(printf '%s\n' "${audit_status}" | awk '/^backlog / {print $2}')
    backlog_limit=$(printf '%s\n' "${audit_status}" | awk '/^backlog_limit/ {print $2}')
    test "${enabled_value}" = "1" && test "${lost_value}" = "0" && test "${backlog_value}" -lt "${backlog_limit}"
    CHECK_RESULT $? 0 0 "audit status mismatch: ${audit_status}"

    # Expected result 2: no runtime rules are loaded and /etc/audit/rules.d exists.
    auditctl -l >"${TEST_DIR}/rules-before.log" 2>&1
    grep -qi "No rules" "${TEST_DIR}/rules-before.log" && test -d /etc/audit/rules.d
    CHECK_RESULT $? 0 0 "runtime rules are not empty or /etc/audit/rules.d is missing: $(cat "${TEST_DIR}/rules-before.log")"

    # Expected result 3: the five watch rules are loaded with their keys.
    auditctl -w /etc/passwd -p wa -k identity_test >"${TEST_DIR}/rule1.log" 2>&1; rule1_rc=$?
    auditctl -w /etc/shadow -p wa -k identity_test >"${TEST_DIR}/rule2.log" 2>&1; rule2_rc=$?
    auditctl -w /usr/bin/sudo -p x -k privilege_test >"${TEST_DIR}/rule3.log" 2>&1; rule3_rc=$?
    auditctl -w /var/log/auth -p wa -k login_fail_test >"${TEST_DIR}/rule4.log" 2>&1; rule4_rc=$?
    auditctl -w /etc/audit/rules.d -p wa -k audit_config_test >"${TEST_DIR}/rule5.log" 2>&1; rule5_rc=$?
    auditctl -l >"${TEST_DIR}/rules-loaded.log" 2>&1
    test "${rule1_rc}" -eq 0 && test "${rule2_rc}" -eq 0 && test "${rule3_rc}" -eq 0 &&
        test "${rule4_rc}" -eq 0 && test "${rule5_rc}" -eq 0 &&
        grep -q "identity_test" "${TEST_DIR}/rules-loaded.log" &&
        grep -q "privilege_test" "${TEST_DIR}/rules-loaded.log" &&
        grep -q "login_fail_test" "${TEST_DIR}/rules-loaded.log" &&
        grep -q "audit_config_test" "${TEST_DIR}/rules-loaded.log"
    CHECK_RESULT $? 0 0 "audit rules were not loaded: $(cat "${TEST_DIR}/rules-loaded.log")"

    # Expected result 4: all four event classes are triggered without command errors.
    useradd audit-tmp >"${TEST_DIR}/trigger.log" 2>&1
    useradd_rc=$?
    userdel -r audit-tmp >>"${TEST_DIR}/trigger.log" 2>&1
    userdel_rc=$?
    sudo -n true >>"${TEST_DIR}/trigger.log" 2>&1
    sudo_rc=$?
    sshpass -p "WrongAudit@1" ssh ${SSH_OPTS} openruyi@127.0.0.1 true >>"${TEST_DIR}/trigger.log" 2>&1
    ssh_rc=$?
    touch /etc/audit/rules.d/trigger-test.rules >>"${TEST_DIR}/trigger.log" 2>&1
    touch_rc=$?
    rm -f /etc/audit/rules.d/trigger-test.rules >>"${TEST_DIR}/trigger.log" 2>&1
    rm_rc=$?
    test "${useradd_rc}" -eq 0 && test "${userdel_rc}" -eq 0 && test "${sudo_rc}" -eq 0 &&
        test "${ssh_rc}" -ne 0 && test "${touch_rc}" -eq 0 && test "${rm_rc}" -eq 0
    CHECK_RESULT $? 0 0 "event trigger failed: useradd=${useradd_rc} userdel=${userdel_rc} sudo=${sudo_rc} ssh=${ssh_rc} touch=${touch_rc} rm=${rm_rc}"

    # Expected results 5a-5d: each key has matching records with the expected fields.
    for key in identity_test privilege_test login_fail_test audit_config_test; do
        ausearch -if "${AUDIT_LOG}" -ts recent -k "${key}" >"${TEST_DIR}/search-${key}.log" 2>&1
        search_rc=$?
        test "${search_rc}" -eq 0 && grep -q "type=" "${TEST_DIR}/search-${key}.log" &&
            grep -q "msg=audit(" "${TEST_DIR}/search-${key}.log" &&
            grep -qE "auid=|uid=" "${TEST_DIR}/search-${key}.log" &&
            grep -q "exe=" "${TEST_DIR}/search-${key}.log" &&
            grep -q "name=" "${TEST_DIR}/search-${key}.log" &&
            grep -q "success=" "${TEST_DIR}/search-${key}.log"
        CHECK_RESULT $? 0 0 "audit records for key ${key} are incomplete: $(tail -n 5 "${TEST_DIR}/search-${key}.log")"
    done

    # Expected result 6a: the summary reports a non-zero account change count.
    aureport --input-logs --summary >"${TEST_DIR}/summary.log" 2>&1
    account_count=$(awk -F: '/[Aa]ccount/ {gsub(/ /, "", $2); print $2; exit}' "${TEST_DIR}/summary.log")
    test -n "${account_count}" && test "${account_count}" -gt 0
    CHECK_RESULT $? 0 0 "no account change recorded in aureport summary: $(grep -i account "${TEST_DIR}/summary.log")"

    # Expected result 6b: file access records include /usr/bin/sudo.
    aureport --input-logs -f >"${TEST_DIR}/files.log" 2>&1
    grep -q "/usr/bin/sudo" "${TEST_DIR}/files.log"
    CHECK_RESULT $? 0 0 "no /usr/bin/sudo access record in aureport -f"

    # Expected result 7a: five rules are written to the persistent rule file.
    {
        echo "-w /etc/passwd -p wa -k identity_test"
        echo "-w /etc/shadow -p wa -k identity_test"
        echo "-w /usr/bin/sudo -p x -k privilege_test"
        echo "-w /var/log/auth -p wa -k login_fail_test"
        echo "-w /etc/audit/rules.d -p wa -k audit_config_test"
    } >"${RULE_FILE}"
    test "$(grep -c "^-w " "${RULE_FILE}")" -eq 5
    CHECK_RESULT $? 0 0 "persistent rule file does not contain five rules"

    # Expected result 7b: after auditctl -D the runtime rule list is empty.
    auditctl -D >"${TEST_DIR}/delete.log" 2>&1
    auditctl -l >"${TEST_DIR}/after-delete.log" 2>&1
    grep -qi "No rules" "${TEST_DIR}/after-delete.log"
    CHECK_RESULT $? 0 0 "runtime rules were not cleared: $(cat "${TEST_DIR}/after-delete.log")"

    # Expected result 7c: augenrules --load succeeds.
    augenrules --load >"${TEST_DIR}/augenrules.log" 2>&1
    CHECK_RESULT $? 0 0 "augenrules --load failed: $(tail -n 10 "${TEST_DIR}/augenrules.log")"

    # Expected result 7d: exactly five rules are active after loading.
    active_rules=$(auditctl -l 2>/dev/null | grep -c "^-w ")
    test "${active_rules}" -eq 5
    CHECK_RESULT $? 0 0 "active rule count is ${active_rules}, expected 5: $(auditctl -l)"

    # Expected result 8a: the rule file is deleted.
    rm -f "${RULE_FILE}"
    test ! -e "${RULE_FILE}"
    CHECK_RESULT $? 0 0 "rule file ${RULE_FILE} still exists"

    # Expected result 8b: auditctl -D leaves no runtime rules.
    auditctl -D >/dev/null 2>&1
    auditctl -l >"${TEST_DIR}/final.log" 2>&1
    grep -qi "No rules" "${TEST_DIR}/final.log"
    CHECK_RESULT $? 0 0 "runtime rules are not empty after cleanup: $(cat "${TEST_DIR}/final.log")"

    # Expected result 8c: the rules directory is removed when this case created it.
    if [ -f "${TEST_DIR}/rules_dir_created" ]; then
        rmdir /etc/audit/rules.d
    fi
    test -f "${TEST_DIR}/rules_dir_created" && test ! -d /etc/audit/rules.d
    dir_rc=$?
    if [ -f "${TEST_DIR}/rules_dir_existed" ]; then
        dir_rc=0
    fi
    test "${dir_rc}" -eq 0
    CHECK_RESULT $? 0 0 "rules directory state is wrong after cleanup"

    # Expected result 8d: auditctl -l still reports No rules.
    auditctl -l >"${TEST_DIR}/final2.log" 2>&1
    grep -qi "No rules" "${TEST_DIR}/final2.log"
    CHECK_RESULT $? 0 0 "unexpected rules remain: $(cat "${TEST_DIR}/final2.log")"
    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -f "${RULE_FILE}" /etc/audit/rules.d/trigger-test.rules
    auditctl -D >/dev/null 2>&1
    userdel -r audit-tmp >/dev/null 2>&1
    if [ -f "${TEST_DIR}/rules_dir_created" ]; then
        rmdir /etc/audit/rules.d >/dev/null 2>&1
    fi
    if [ -s "${TEST_DIR}/shadow.bak" ]; then
        usermod -p "$(cut -d: -f2 "${TEST_DIR}/shadow.bak")" openruyi
    fi
    rm -rf "${TEST_DIR}"
    DNF_REMOVE 1
    LOG_INFO "End to restore the test environment."
}

main "$@"
