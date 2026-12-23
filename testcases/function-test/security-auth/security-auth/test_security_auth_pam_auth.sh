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

# PAM password change face: passwd runs locally and expect answers each prompt
# exactly once. root starts it as the target account (`su - <user> -c passwd`),
# so pam_pwquality applies instead of root's upstream exemption; a non-root
# caller drives `passwd` directly. Every answer is logged with the elapsed time
# measured by expect, so the next run shows which prompts were answered instead
# of inferring it from a missing hang line. A password-quality rejection is
# recognised from passwd's own message, so the reason is logged instead of being
# inferred from the exit code.
function pam_passwd() {
    local user=$1 cur=$2 new=$3
    local exp="${TEST_DIR}/pam_passwd.exp"
    local log="${TEST_DIR}/pam_passwd.log"
    local as_root=1 mode line answers rc reason
    [ "$(id -un)" = root ] || as_root=0
    if [ "${as_root}" -eq 1 ]; then
        mode="su - ${user} -c passwd"
    else
        mode="passwd ${user}"
    fi
    {
        cat <<'EOF'
set timeout 10
log_user 1
set t0 [clock seconds]
proc answered {what} {
    global t0
    send_user "\nPAM_ANSWERED: $what at t=[expr {[clock seconds] - $t0}]\n"
}
EOF
        if [ "${as_root}" -eq 1 ]; then
            cat <<'EOF'
spawn su - $env(PAM_USER) -c passwd
EOF
        else
            cat <<'EOF'
spawn passwd $env(PAM_USER)
EOF
        fi
        cat <<'EOF'
expect {
    -re {[Rr]etype.*[Pp]assword} { answered "Retype password"; send -- "$env(PAM_NEW)\r"; exp_continue }
    -re {[Cc]urrent.*[Pp]assword} { answered "Current password"; send -- "$env(PAM_CUR)\r"; exp_continue }
    -re {[Nn]ew.*[Pp]assword} { answered "New password"; send -- "$env(PAM_NEW)\r"; exp_continue }
    -re {BAD PASSWORD|too short|not changed|authentication token manipulation error} {
        send_user "\nPAM_REJECT: $expect_out(0,string)\n"
        exit 1
    }
    timeout { send_user "\nPAM_TIMEOUT\n"; exit 124 }
    eof {}
}
catch wait result
exit [lindex $result 3]
EOF
    } >"${exp}"
    LOG_INFO "PAM password change of ${user} is driven by: ${mode}"
    PAM_USER="${user}" PAM_CUR="${cur}" PAM_NEW="${new}" \
        timeout 20 expect -f "${exp}" 2>&1 | tee "${log}"
    rc=${PIPESTATUS[0]}
    reason=$(grep -m1 '^PAM_REJECT: ' "${log}")
    if [ -n "${reason}" ]; then
        LOG_INFO "PAM rejected the new password of ${user}: ${reason#PAM_REJECT: }"
    fi
    answers=$(grep -c '^PAM_ANSWERED: ' "${log}")
    while IFS= read -r line; do
        LOG_INFO "answered ${line#PAM_ANSWERED: }"
    done < <(grep '^PAM_ANSWERED: ' "${log}")
    if [ "${answers}" -eq 0 ]; then
        # No prompt was ever answered: the interaction itself failed (no tty,
        # su refused the login, expect could not spawn). This is a hard red with
        # its own message, never a hang.
        LOG_ERROR "${mode} failed: rc=${rc} $(tail -n 2 "${log}" | tr '\n' ' ')"
        return 1
    fi
    if [ "${rc}" -eq 124 ]; then
        LOG_ERROR "expect passwd hung 20s: timeout 20 expect -f ${exp} (${mode})"
    fi
    return "${rc}"
}

# sshd password authentication face: one non-interactive probe, bounded so a
# re-prompt cannot hang the case. 0 means the password was accepted.
function ssh_auth_check() {
    local user=$1 pass=$2
    timeout 20 sshpass -p "${pass}" ssh -o StrictHostKeyChecking=no \
        -o UserKnownHostsFile=/dev/null -o ConnectTimeout=10 \
        -o NumberOfPasswordPrompts=1 -o PreferredAuthentications=password \
        -o PubkeyAuthentication=no "${user}@127.0.0.1" true >/dev/null 2>&1
    return $?
}

# A returned pam_passwd is not proof that PAM accepted the change, so both
# passwords are probed. changed=0 expects the old one rejected and the new one
# accepted; changed=1 expects the change refused and the old one still accepted.
function check_passwd_result() {
    local user=$1 old=$2 new=$3 changed=$4
    local old_rc new_rc old_msg new_msg rc
    ssh_auth_check "${user}" "${old}"
    old_rc=$?
    ssh_auth_check "${user}" "${new}"
    new_rc=$?
    # The message names what was observed; only the state the step expects is
    # written as "(expected)". An old password rejected after a successful change
    # is the point of the check, so it must not read like a failure.
    if [ "${changed}" -eq 0 ]; then
        test "${old_rc}" -ne 0 && test "${new_rc}" -eq 0
        rc=$?
        if [ "${old_rc}" -ne 0 ]; then
            old_msg="old rejected (expected)"
        else
            old_msg="old still accepted"
        fi
        if [ "${new_rc}" -eq 0 ]; then
            new_msg="new accepted (expected)"
        else
            new_msg="new rejected"
        fi
        CHECK_RESULT "${rc}" 0 0 "PAM password change of ${user} is not effective: ${old_msg} old=${old_rc}, ${new_msg} new=${new_rc}"
    else
        test "${old_rc}" -eq 0 && test "${new_rc}" -ne 0
        rc=$?
        if [ "${old_rc}" -eq 0 ]; then
            old_msg="old accepted (expected)"
        else
            old_msg="old rejected"
        fi
        if [ "${new_rc}" -ne 0 ]; then
            new_msg="new rejected (expected)"
        else
            new_msg="new accepted"
        fi
        CHECK_RESULT "${rc}" 0 0 "refused PAM password change of ${user} altered the logins: ${old_msg} old=${old_rc}, ${new_msg} new=${new_rc}"
    fi
}

function ssh_run() {
    local user=$1 pass=$2 cmd=$3
    # stdout only: ssh writes "Warning: Permanently added ..." to stderr when
    # UserKnownHostsFile=/dev/null, and the callers below compare the result to an
    # exact string. stderr goes to a file so a failure still has evidence.
    sshpass -p "${pass}" ssh -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null \
        -o ConnectTimeout=10 "${user}@127.0.0.1" "${cmd}" 2>"${TEST_DIR}/ssh-run.err"
}

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    DNF_INSTALL "openssh-server openssh-clients pam sshpass expect"
    DNF_INSTALL "diffutils"
    # passwd is driven locally through expect; a missing expect is a red case,
    # not a reason to skip (the password change face would not be exercised).
    if ! command -v expect >/dev/null 2>&1; then
        LOG_ERROR "expect is unavailable, the PAM password change cannot be driven"
        exit 1
    fi
    rpm -q diffutils >/dev/null 2>&1
    CHECK_RESULT $? 0 0 "diffutils is required for this case's comparisons but it is not installed"
    LOG_INFO "diff: $(command -v diff) $(diff --version | head -n 1)"
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    if [ "$(id -u)" -ne 0 ]; then
        LOG_ERROR "root is required to modify PAM and create users; current uid=$(id -u)"
        exit 1
    fi

    systemctl start sshd >"${TEST_DIR}/sshd-start.log" 2>&1
    sshd_start_rc=$?
    if [ "${sshd_start_rc}" -ne 0 ] || [ "$(systemctl is-active sshd 2>/dev/null)" != "active" ]; then
        # openssh-server is installed by this case; a unit that does not start is a
        # product/configuration failure, not an environment that is "not ready".
        LOG_ERROR "openssh-server is installed but sshd did not become active (start rc=${sshd_start_rc}): $(tail -n 3 "${TEST_DIR}/sshd-start.log" | tr '\n' ' ')"
        exit 1
    fi
    PASSWD_AUTH=$(readlink -f /etc/pam.d/password-auth)
    SYSTEM_AUTH=$(readlink -f /etc/pam.d/system-auth)
    if [ ! -f "${PASSWD_AUTH}" ] || [ ! -f "${SYSTEM_AUTH}" ]; then
        # authselect's PAM files are shipped by the pam/authselect packages; missing
        # files mean the package content is broken, so this is red instead of a skip.
        LOG_ERROR "authselect PAM files are missing: password-auth='${PASSWD_AUTH}' system-auth='${SYSTEM_AUTH}'"
        exit 1
    fi
    cp -f "${PASSWD_AUTH}" "${TEST_DIR}/password-auth.bak"
    cp -f "${SYSTEM_AUTH}" "${TEST_DIR}/system-auth.bak"
    if ! id -u openruyi >/dev/null 2>&1; then
        LOG_ERROR "the default user openruyi is missing: the sshd password face cannot be exercised"
        exit 1
    fi
    grep -E "^openruyi:" /etc/shadow >"${TEST_DIR}/openruyi.shadow.bak"
    if [ ! -s "${TEST_DIR}/openruyi.shadow.bak" ]; then
        LOG_ERROR "cannot snapshot the shadow entry of openruyi"
        exit 1
    fi
    echo "openruyi:${USER_PASS}" | chpasswd
    if [ $? -ne 0 ]; then
        LOG_ERROR "chpasswd failed for openruyi"
        exit 1
    fi
    openruyi_hash=$(getent shadow openruyi | cut -d: -f2)
    if [ -z "${openruyi_hash}" ] || [ "${openruyi_hash:0:1}" = "!" ]; then
        LOG_ERROR "password of openruyi was not stored: '${openruyi_hash}'"
        exit 1
    fi
    if ! id -u "${PAM_USER}" >/dev/null 2>&1; then
        useradd -m "${PAM_USER}"
        printf '%s\n%s\n' "${PAM_PASS}" "${PAM_PASS}" | passwd "${PAM_USER}" >"${TEST_DIR}/pam_user_passwd.log" 2>&1
        if [ $? -ne 0 ]; then
            LOG_ERROR "cannot set the password of ${PAM_USER}: $(cat "${TEST_DIR}/pam_user_passwd.log")"
            exit 1
        fi
        pam_user_hash=$(getent shadow "${PAM_USER}" | cut -d: -f2)
        if [ -z "${pam_user_hash}" ] || [ "${pam_user_hash:0:1}" = "!" ]; then
            LOG_ERROR "password of ${PAM_USER} was not stored: '${pam_user_hash}'"
            exit 1
        fi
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

    # Expected result 3: sshd password authentication (face 2) admits the correct
    # password non-interactively and opens a session. This face is independent of
    # the PAM password change; its messages name sshd, never PAM.
    ssh_auth_check openruyi "${USER_PASS}"
    sshd_ok_rc=$?
    journalctl --since '-15 min' --no-pager >"${TEST_DIR}/auth.log" 2>/dev/null
    grep -q "session opened for user openruyi" "${TEST_DIR}/auth.log"
    session_rc=$?
    test "${sshd_ok_rc}" -eq 0 && test "${session_rc}" -eq 0
    CHECK_RESULT $? 0 0 "sshd password auth failed for openruyi: auth=${sshd_ok_rc} session=${session_rc}"
    if [ "${sshd_ok_rc}" -ne 0 ]; then
        LOG_ERROR "sshd password auth rejected the correct password of openruyi, rc=${sshd_ok_rc}"
    fi

    # Expected result 4: a wrong openruyi password is denied by sshd and logged
    # as a pam_unix failure.
    ssh_auth_check openruyi "WrongPass@1"
    wrong_rc=$?
    journalctl --since '-2 min' --no-pager >"${TEST_DIR}/auth-fail.log" 2>/dev/null
    grep -q "authentication failure.*user=openruyi\|Failed password for openruyi" "${TEST_DIR}/auth-fail.log"
    fail_log_rc=$?
    test "${wrong_rc}" -ne 0 && test "${fail_log_rc}" -eq 0
    CHECK_RESULT $? 0 0 "sshd password auth accepted a wrong password of openruyi: rc=${wrong_rc} log=${fail_log_rc}"
    if [ "${wrong_rc}" -eq 0 ]; then
        LOG_ERROR "sshd password auth accepted the wrong password of openruyi"
    fi

    # Expected result 5.1: a 6-digit weak password is rejected through PAM, an
    # 8-15 char one is accepted; both directions are verified by logging in.
    # Boundary (documented, not a failure): a root-initiated password change is
    # exempt from pam_pwquality upstream, so this face drives passwd inside the
    # target account via `su - <user> -c passwd` instead of as root.
    LOG_INFO "[boundary] root password change bypasses pwquality (enforce_for_root=off, upstream default)"
    pam_passwd "${PAM_USER}" "${PAM_PASS}" "123456" >"${TEST_DIR}/weak.log"
    weak_rc=$?
    check_passwd_result "${PAM_USER}" "${PAM_PASS}" "123456" 1
    pam_passwd "${PAM_USER}" "${PAM_PASS}" "Compliant@1" >"${TEST_DIR}/compliant.log"
    compliant_rc=$?
    check_passwd_result "${PAM_USER}" "${PAM_PASS}" "Compliant@1" 0
    # The rejection reason is logged, not asserted: passwd's wording is localised and
    # version dependent. The verdict is the exit code plus the login probes above
    # (check_passwd_result proves the weak password did not take effect).
    weak_reason=$(grep -miE "too short|BAD PASSWORD|not changed" "${TEST_DIR}/weak.log" | head -n 1)
    LOG_INFO "weak password rejection text: ${weak_reason:-<none>}"
    test "${weak_rc}" -ne 0 && test "${compliant_rc}" -eq 0
    CHECK_RESULT $? 0 0 "PAM password quality mismatch: weak=${weak_rc} compliant=${compliant_rc}: $(tail -n 3 "${TEST_DIR}/weak.log")"

    # Expected result 5.3: minlen=16 rejects an 8-15 char password and leaves it unchanged.
    sed -i 's/\(pam_pwquality\.so.*local_users_only\)/\1 minlen=16/' "${SYSTEM_AUTH}"
    grep -q "minlen=16" "${SYSTEM_AUTH}"
    minlen_added=$?
    pam_passwd "${PAM_USER}" "Compliant@1" "Compliant@2" >"${TEST_DIR}/minlen.log"
    minlen_rc=$?
    check_passwd_result "${PAM_USER}" "Compliant@1" "Compliant@2" 1
    minlen_reason=$(grep -miE "length|too short|BAD PASSWORD" "${TEST_DIR}/minlen.log" | head -n 1)
    LOG_INFO "minlen rejection text: ${minlen_reason:-<none>}"
    test "${minlen_added}" -eq 0 && test "${minlen_rc}" -ne 0
    CHECK_RESULT $? 0 0 "PAM minlen policy mismatch: added=${minlen_added} rc=${minlen_rc}: $(tail -n 3 "${TEST_DIR}/minlen.log")"

    # Expected result 5.4: after restoring the file the same password can be set.
    cp -f "${TEST_DIR}/system-auth.bak" "${SYSTEM_AUTH}"
    pam_passwd "${PAM_USER}" "Compliant@1" "Compliant@2" >"${TEST_DIR}/restored.log"
    test $? -eq 0
    CHECK_RESULT $? 0 0 "PAM password cannot be set after restoring system-auth: $(tail -n 3 "${TEST_DIR}/restored.log")"

    check_passwd_result "${PAM_USER}" "Compliant@1" "Compliant@2" 0

    # Expected result 6.1: without faillock, five sshd password failures do not
    # block a correct login.
    for i in 1 2 3 4 5; do
        ssh_auth_check "${PAM_USER}" "BadPass@${i}"
    done
    no_faillock_login=$(ssh_run "${PAM_USER}" "Compliant@2" "echo NOFAILLOCK_OK")
    test "${no_faillock_login}" = "NOFAILLOCK_OK"
    CHECK_RESULT $? 0 0 "correct login failed before faillock was enabled: '${no_faillock_login}'"

    # Expected result 6.2: the three faillock lines are inserted into password-auth.
    sed -i '/^auth.*pam_env\.so/a auth        required      pam_faillock.so preauth' "${PASSWD_AUTH}"
    sed -i '/^auth.*pam_unix\.so/a auth        [default=die] pam_faillock.so authfail' "${PASSWD_AUTH}"
    sed -i '/^account.*pam_unix\.so/i account     required      pam_faillock.so' "${PASSWD_AUTH}"
    # The three lines above are this script's own sed edits, so counting them only
    # proves the edits ran. The system verdict is the lockout behaviour in 6.3.
    faillock_lines=$(grep -c "pam_faillock.so" "${PASSWD_AUTH}")
    LOG_INFO "pam_faillock.so lines in ${PASSWD_AUTH}: ${faillock_lines} (self-edit evidence, not a verdict)"

    # Expected result 6.3: after 3 recorded failures the correct password is rejected.
    for i in 1 2 3 4 5; do
        ssh_auth_check "${PAM_USER}" "WrongLock@${i}"
    done
    faillock_count=$(faillock --user "${PAM_USER}" 2>/dev/null | grep -cE "^${PAM_USER}")
    locked_login=$(ssh_run "${PAM_USER}" "Compliant@2" "echo LOCKED_OK")
    locked_stderr=$(cat "${TEST_DIR}/ssh-run.err" 2>/dev/null | tr '\n' ' ')
    # ssh_run returns stdout only, so "did the login get through?" is an exact string
    # comparison. 6.1 proved the same command prints LOCKED_OK while unlocked, so a
    # different value here means the lockout rejected it (empty is also "no session").
    test "${faillock_count}" -ge 3 && test "${locked_login}" != "LOCKED_OK"
    CHECK_RESULT $? 0 0 "lockout mismatch: failures=${faillock_count} login='${locked_login}' stderr='${locked_stderr}'"

    # Expected result 6.4: after reset the correct password logs in again.
    faillock --user "${PAM_USER}" --reset >/dev/null 2>&1
    unlocked_login=$(ssh_run "${PAM_USER}" "Compliant@2" "echo UNLOCKED_OK")
    unlocked_stderr=$(cat "${TEST_DIR}/ssh-run.err" 2>/dev/null | tr '\n' ' ')
    test "${unlocked_login}" = "UNLOCKED_OK"
    CHECK_RESULT $? 0 0 "login failed after faillock reset: '${unlocked_login}' stderr='${unlocked_stderr}'"

    # Expected result 6.5: after restoring password-auth five failures do not block login.
    cp -f "${TEST_DIR}/password-auth.bak" "${PASSWD_AUTH}"
    for i in 1 2 3 4 5; do
        ssh_auth_check "${PAM_USER}" "WrongAfter@${i}"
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
