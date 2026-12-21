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
# @Desc      :   PAM authentication, password quality and faillock lockout
# @TC        :   TC-TR-0013-03
# @Upstream  :   testcases/functional/security-auth/TC-TR-0013-03.md
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

TEST_DIR="/tmp/oe_test_security_auth_pam"
PAM_USER="pam-test"
PAM_PASS="PamTest@123"
USER_PASS="PamUser@123"
SSH_OPTS="-tt -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=10"

function ssh_passwd() {
    local user=$1 cur=$2 new=$3
    # ssh authentication consumes one line, passwd asks for the current
    # password, the new one and the confirmation; -tt keeps passwd on a tty,
    # and the auth options stop ssh from prompting again after a rejection.
    # timeout bounds the hang: passwd wait on /dev/tty never returns on its own.
    local passwd_cmd=(timeout 20 sshpass -p "${cur}" ssh ${SSH_OPTS}
        -o NumberOfPasswordPrompts=1 -o PreferredAuthentications=password
        -o PubkeyAuthentication=no "${user}@127.0.0.1" passwd)
    printf '%s\n%s\n%s\n%s\n' "${cur}" "${cur}" "${new}" "${new}" |
        "${passwd_cmd[@]}"
    local rc=$?
    if [ "${rc}" -eq 124 ]; then
        LOG_ERROR "ssh_passwd hung 20s: ${passwd_cmd[*]}"
    fi
    return "${rc}"
}

# Probe one password over ssh: 0 when PAM accepts it, non-zero otherwise.
# The probe is bounded as well, otherwise a re-prompt would hang the case.
function ssh_auth_check() {
    local user=$1 pass=$2
    timeout 20 sshpass -p "${pass}" ssh -o StrictHostKeyChecking=no \
        -o UserKnownHostsFile=/dev/null -o ConnectTimeout=10 \
        -o NumberOfPasswordPrompts=1 -o PreferredAuthentications=password \
        -o PubkeyAuthentication=no "${user}@127.0.0.1" true >/dev/null 2>&1
    return $?
}

# A returned ssh_passwd is not proof that PAM accepted the change, so both
# passwords are probed. changed=0 expects the old one rejected and the new one
# accepted; changed=1 expects the change refused and the old one still accepted.
function check_passwd_result() {
    local user=$1 old=$2 new=$3 changed=$4
    ssh_auth_check "${user}" "${old}"
    local old_rc=$?
    ssh_auth_check "${user}" "${new}"
    local new_rc=$?
    if [ "${changed}" -eq 0 ]; then
        test "${old_rc}" -ne 0 && test "${new_rc}" -eq 0
        CHECK_RESULT $? 0 0 "${user}: old password still valid or new one rejected (old=${old_rc} want non-zero, new=${new_rc} want 0)"
    else
        test "${old_rc}" -eq 0 && test "${new_rc}" -ne 0
        CHECK_RESULT $? 0 0 "${user}: refused change altered the logins (old=${old_rc} want 0, new=${new_rc} want non-zero)"
    fi
}

function ssh_run() {
    local user=$1 pass=$2 cmd=$3
    sshpass -p "${pass}" ssh -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null \
        -o ConnectTimeout=10 "${user}@127.0.0.1" "${cmd}" 2>&1
}

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    DNF_INSTALL "openssh-server openssh-clients pam sshpass"
    DNF_INSTALL "diffutils"
    rpm -q diffutils >/dev/null 2>&1
    CHECK_RESULT $? 0 0 "diffutils is required for this case's comparisons but it is not installed"
    LOG_INFO "diff: $(command -v diff) $(diff --version | head -n 1)"
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    if [ "$(id -u)" -ne 0 ]; then
        LOG_WARN "skip: root is required to modify PAM and create users"
        exit 255
    fi
    systemctl start sshd >/dev/null 2>&1
    if [ "$(systemctl is-active sshd 2>/dev/null)" != "active" ]; then
        LOG_WARN "skip: sshd is not running"
        exit 255
    fi
    PASSWD_AUTH=$(readlink -f /etc/pam.d/password-auth)
    SYSTEM_AUTH=$(readlink -f /etc/pam.d/system-auth)
    if [ ! -f "${PASSWD_AUTH}" ] || [ ! -f "${SYSTEM_AUTH}" ]; then
        LOG_WARN "skip: authselect PAM files are missing"
        exit 255
    fi
    cp -f "${PASSWD_AUTH}" "${TEST_DIR}/password-auth.bak"
    cp -f "${SYSTEM_AUTH}" "${TEST_DIR}/system-auth.bak"
    grep -E "^openruyi:" /etc/shadow >"${TEST_DIR}/openruyi.shadow.bak"
    echo "openruyi:${USER_PASS}" | chpasswd
    if ! id -u "${PAM_USER}" >/dev/null 2>&1; then
        useradd -m "${PAM_USER}"
        printf '%s\n%s\n' "${PAM_PASS}" "${PAM_PASS}" | passwd "${PAM_USER}" >/dev/null 2>&1
        touch "${TEST_DIR}/pam_user_created"
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    # Expected result 1: sshd/passwd PAM stacks reference the expected files and modules.
    grep -q "password-auth" /etc/pam.d/sshd && grep -q "system-auth" /etc/pam.d/passwd &&
        for file in "${PASSWD_AUTH}" "${SYSTEM_AUTH}"; do
            grep -q "pam_unix" "${file}" && grep -q "pam_pwquality" "${file}" && grep -q "pam_limits" "${file}" || exit 1
        done
    CHECK_RESULT $? 0 0 "PAM stack does not reference the expected files/modules"

    # Expected result 2: pam-test exists and is not in the wheel group.
    id -u "${PAM_USER}" >/dev/null 2>&1 && ! id -nG "${PAM_USER}" | grep -qw "wheel"
    CHECK_RESULT $? 0 0 "${PAM_USER} does not exist or unexpectedly belongs to wheel"

    # Expected result 3: a valid openruyi login prints PAM_OK and opens a session.
    pam_ok=$(ssh_run openruyi "${USER_PASS}" "echo PAM_OK")
    pam_ok_rc=$?
    journalctl --since '-15 min' --no-pager >"${TEST_DIR}/auth.log" 2>/dev/null
    grep -q "session opened for user openruyi" "${TEST_DIR}/auth.log"
    session_rc=$?
    test "${pam_ok_rc}" -eq 0 && test "${pam_ok}" = "PAM_OK" && test "${session_rc}" -eq 0
    CHECK_RESULT $? 0 0 "valid login/session record failed: rc=${pam_ok_rc} out='${pam_ok}' session=${session_rc}"

    # Expected result 4: a wrong openruyi password is denied and logged as a pam_unix failure.
    ssh_passwd openruyi "WrongPass@1" "WrongPass@2" >"${TEST_DIR}/wrong.log" 2>&1
    wrong_rc=$?
    journalctl --since '-2 min' --no-pager >"${TEST_DIR}/auth-fail.log" 2>/dev/null
    grep -q "authentication failure.*user=openruyi\|Failed password for openruyi" "${TEST_DIR}/auth-fail.log"
    fail_log_rc=$?
    test "${wrong_rc}" -ne 0 && test "${fail_log_rc}" -eq 0
    CHECK_RESULT $? 0 0 "wrong password handling failed: rc=${wrong_rc} log=${fail_log_rc}: $(tail -n 3 "${TEST_DIR}/wrong.log")"

    check_passwd_result openruyi "${USER_PASS}" "WrongPass@2" 1

    # Expected result 5.1: a 6-digit weak password is rejected, an 8-15 char one is accepted.
    ssh_passwd "${PAM_USER}" "${PAM_PASS}" "123456" >"${TEST_DIR}/weak.log" 2>&1
    weak_rc=$?
    ssh_passwd "${PAM_USER}" "${PAM_PASS}" "Compliant@1" >"${TEST_DIR}/compliant.log" 2>&1
    compliant_rc=$?
    test "${weak_rc}" -ne 0 && grep -qiE "too short|BAD PASSWORD|not changed" "${TEST_DIR}/weak.log" && test "${compliant_rc}" -eq 0
    CHECK_RESULT $? 0 0 "password quality mismatch: weak=${weak_rc} compliant=${compliant_rc}: $(tail -n 3 "${TEST_DIR}/weak.log")"

    check_passwd_result "${PAM_USER}" "${PAM_PASS}" "123456" 1
    check_passwd_result "${PAM_USER}" "${PAM_PASS}" "Compliant@1" 0

    # Expected result 5.2: the backup equals the real PAM file content.
    cmp -s "${TEST_DIR}/system-auth.bak" "${SYSTEM_AUTH}"
    CHECK_RESULT $? 0 0 "system-auth backup does not match the real file"

    # Expected result 5.3: minlen=16 rejects an 8-15 char password and leaves it unchanged.
    sed -i 's/\(pam_pwquality\.so.*local_users_only\)/\1 minlen=16/' "${SYSTEM_AUTH}"
    grep -q "minlen=16" "${SYSTEM_AUTH}"
    minlen_added=$?
    ssh_passwd "${PAM_USER}" "Compliant@1" "Compliant@2" >"${TEST_DIR}/minlen.log" 2>&1
    minlen_rc=$?
    test "${minlen_added}" -eq 0 && test "${minlen_rc}" -ne 0 &&
        grep -qiE "length|too short|BAD PASSWORD" "${TEST_DIR}/minlen.log"
    CHECK_RESULT $? 0 0 "minlen policy mismatch: added=${minlen_added} rc=${minlen_rc}: $(tail -n 3 "${TEST_DIR}/minlen.log")"

    check_passwd_result "${PAM_USER}" "Compliant@1" "Compliant@2" 1

    # Expected result 5.4: after restoring the file the same password can be set.
    cp -f "${TEST_DIR}/system-auth.bak" "${SYSTEM_AUTH}"
    ssh_passwd "${PAM_USER}" "Compliant@1" "Compliant@2" >"${TEST_DIR}/restored.log" 2>&1
    test $? -eq 0
    CHECK_RESULT $? 0 0 "password cannot be set after restoring system-auth: $(tail -n 3 "${TEST_DIR}/restored.log")"

    check_passwd_result "${PAM_USER}" "Compliant@1" "Compliant@2" 0

    # Expected result 6.1: without faillock, five failures do not block a correct login.
    for i in 1 2 3 4 5; do
        ssh_passwd "${PAM_USER}" "BadPass@${i}" "BadPass@${i}" >/dev/null 2>&1
    done
    no_faillock_login=$(ssh_run "${PAM_USER}" "Compliant@2" "echo NOFAILLOCK_OK")
    test "${no_faillock_login}" = "NOFAILLOCK_OK"
    CHECK_RESULT $? 0 0 "correct login failed before faillock was enabled: '${no_faillock_login}'"

    # Expected result 6.2: the three faillock lines are inserted into password-auth.
    sed -i '/^auth.*pam_env\.so/a auth        required      pam_faillock.so preauth' "${PASSWD_AUTH}"
    sed -i '/^auth.*pam_unix\.so/a auth        [default=die] pam_faillock.so authfail' "${PASSWD_AUTH}"
    sed -i '/^account.*pam_unix\.so/i account     required      pam_faillock.so' "${PASSWD_AUTH}"
    faillock_lines=$(grep -c "pam_faillock.so" "${PASSWD_AUTH}")
    test "${faillock_lines}" -eq 3
    CHECK_RESULT $? 0 0 "faillock lines not inserted correctly, count=${faillock_lines}"

    # Expected result 6.3: after 3 recorded failures the correct password is rejected.
    for i in 1 2 3 4 5; do
        ssh_passwd "${PAM_USER}" "WrongLock@${i}" "WrongLock@${i}" >/dev/null 2>&1
    done
    faillock_count=$(faillock --user "${PAM_USER}" 2>/dev/null | grep -cE "^${PAM_USER}")
    locked_login=$(ssh_run "${PAM_USER}" "Compliant@2" "echo LOCKED_OK")
    test "${faillock_count}" -ge 3 && printf '%s\n' "${locked_login}" | grep -qvi "LOCKED_OK"
    CHECK_RESULT $? 0 0 "lockout mismatch: failures=${faillock_count} login='${locked_login}'"

    # Expected result 6.4: after reset the correct password logs in again.
    faillock --user "${PAM_USER}" --reset >/dev/null 2>&1
    unlocked_login=$(ssh_run "${PAM_USER}" "Compliant@2" "echo UNLOCKED_OK")
    test "${unlocked_login}" = "UNLOCKED_OK"
    CHECK_RESULT $? 0 0 "login failed after faillock reset: '${unlocked_login}'"

    # Expected result 6.5: after restoring password-auth five failures do not block login.
    cp -f "${TEST_DIR}/password-auth.bak" "${PASSWD_AUTH}"
    for i in 1 2 3 4 5; do
        ssh_passwd "${PAM_USER}" "WrongAfter@${i}" "WrongAfter@${i}" >/dev/null 2>&1
    done
    after_restore_login=$(ssh_run "${PAM_USER}" "Compliant@2" "echo RESTORED_OK")
    test "${after_restore_login}" = "RESTORED_OK"
    CHECK_RESULT $? 0 0 "login failed after restoring password-auth: '${after_restore_login}'"

    # Expected result 7: session open/close records exist for both accounts.
    journalctl --since '-30 min' --no-pager >"${TEST_DIR}/sessions.log" 2>/dev/null
    grep -q "session opened for user openruyi" "${TEST_DIR}/sessions.log" &&
        grep -q "session closed for user openruyi" "${TEST_DIR}/sessions.log" &&
        grep -q "session opened for user ${PAM_USER}" "${TEST_DIR}/sessions.log" &&
        grep -q "session closed for user ${PAM_USER}" "${TEST_DIR}/sessions.log"
    CHECK_RESULT $? 0 0 "session open/close records are incomplete"

    # Expected result 8: PAM files match the baseline, the test user is gone and openruyi can log in.
    cmp -s "${TEST_DIR}/password-auth.bak" "${PASSWD_AUTH}"
    passwd_cmp=$?
    cmp -s "${TEST_DIR}/system-auth.bak" "${SYSTEM_AUTH}"
    system_cmp=$?
    userdel -rf "${PAM_USER}" >/dev/null 2>&1
    rm -f "${TEST_DIR}/pam_user_created"
    final_login=$(ssh_run openruyi "${USER_PASS}" "echo FINAL_OK")
    test "${passwd_cmp}" -eq 0 && test "${system_cmp}" -eq 0 && ! id -u "${PAM_USER}" >/dev/null 2>&1 &&
        test "${final_login}" = "FINAL_OK"
    CHECK_RESULT $? 0 0 "final state mismatch: pam=${passwd_cmp}/${system_cmp} login='${final_login}'"
    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    if [ -n "${PASSWD_AUTH:-}" ] && [ -f "${TEST_DIR}/password-auth.bak" ]; then
        cp -f "${TEST_DIR}/password-auth.bak" "${PASSWD_AUTH}"
    fi
    if [ -n "${SYSTEM_AUTH:-}" ] && [ -f "${TEST_DIR}/system-auth.bak" ]; then
        cp -f "${TEST_DIR}/system-auth.bak" "${SYSTEM_AUTH}"
    fi
    if [ -s "${TEST_DIR}/openruyi.shadow.bak" ]; then
        usermod -p "$(cut -d: -f2 "${TEST_DIR}/openruyi.shadow.bak")" openruyi
    fi
    if [ -f "${TEST_DIR}/pam_user_created" ]; then
        userdel -rf "${PAM_USER}" >/dev/null 2>&1
    fi
    rm -rf "${TEST_DIR}"
    DNF_REMOVE 1
    LOG_INFO "End to restore the test environment."
}

main "$@"
