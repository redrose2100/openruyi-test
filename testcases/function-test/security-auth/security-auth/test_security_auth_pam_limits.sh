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
# @Desc      :   PAM authorisation for sudo/su and pam_limits enforcement
# @TC        :   TC-TR-0013-04
# @Upstream  :   testcases/functional/security-auth/TC-TR-0013-04.md
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

TEST_DIR="/tmp/oe_test_security_auth_limits"
SUDO_USER="sudoer-test"
NOSUDO_USER="nosudo-test"
# A third account: it is a wheel member, but it is not a sudoer and its name says
# what it proves. nosudo-test stays out of wheel so it keeps meaning "not a sudoer".
WHEEL_USER="wheel-test"
TEST_PASS="PamLimit@123"
LIMITS_FILE="/etc/security/limits.d/99-nofile-test.conf"
SUDOERS_WHEEL_FILE="/etc/sudoers.d/99-pam-wheel-test"

# A wheel or root rule may live in /etc/sudoers or in a drop-in, and sudo accepts
# both the (ALL) and (ALL:ALL) runas forms. Matching either form keeps the
# baseline assertion real instead of relaxing it into an always-pass.
function has_sudoers_rule() {
    local who=$1
    grep -hqE "^[[:space:]]*${who}[[:space:]]+ALL=\(ALL(:ALL)?\)[[:space:]]+ALL([[:space:]]|\$)" \
        /etc/sudoers /etc/sudoers.d/* 2>/dev/null
}

function pre_test() {
    local line
    LOG_INFO "Start to prepare the test environment."
    DNF_INSTALL "pam sudo util-linux"
    DNF_INSTALL "diffutils"
    rpm -q diffutils >/dev/null 2>&1
    CHECK_RESULT $? 0 0 "diffutils is required for this case's comparisons but it is not installed"
    LOG_INFO "diff: $(command -v diff) $(diff --version | head -n 1)"
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    if [ "$(id -u)" -ne 0 ]; then
        LOG_ERROR "root is required to create users and limits files; current uid=$(id -u)"
        exit 1
    fi
    cp -f /etc/sudoers "${TEST_DIR}/sudoers.bak"
    ls -A /etc/sudoers.d >"${TEST_DIR}/sudoers.d.bak" 2>/dev/null
    grep -c . /etc/sudoers >"${TEST_DIR}/sudoers.lines.bak"
    LOG_INFO "sudoers snapshot: /etc/sudoers non-empty lines=$(cat "${TEST_DIR}/sudoers.lines.bak") sudoers.d='$(tr '\n' ' ' <"${TEST_DIR}/sudoers.d.bak")'"
    getent group wheel >"${TEST_DIR}/wheel.bak"
    ls -A /etc/security/limits.d >"${TEST_DIR}/limits.bak" 2>/dev/null
    # Evidence first: the rules and the drop-in listing decide whether the %wheel
    # precondition has to be created below.
    grep -n '%wheel\|^root\|includedir' /etc/sudoers /etc/sudoers.d/* 2>/dev/null | while IFS= read -r line; do
        LOG_INFO "sudoers evidence: ${line}"
    done
    visudo -c >"${TEST_DIR}/visudo-baseline.log" 2>&1
    visudo_baseline_rc=$?
    while IFS= read -r line; do
        LOG_INFO "visudo -c: ${line}"
    done <"${TEST_DIR}/visudo-baseline.log"
    # A baseline that visudo already rejects makes every later sudo/su verdict
    # meaningless, so it is a failure rather than a log line.
    CHECK_RESULT "${visudo_baseline_rc}" 0 0 "baseline sudoers is not valid: $(tr '\n' ' ' <"${TEST_DIR}/visudo-baseline.log")"
    if ! has_sudoers_rule '%wheel'; then
        # No %wheel rule anywhere: creating it is the precondition, not permission
        # to relax the assertion above, so the wheel distinction can be exercised.
        LOG_INFO "no %wheel rule in /etc/sudoers or /etc/sudoers.d: creating ${SUDOERS_WHEEL_FILE}"
        printf '%%wheel ALL=(ALL) ALL\n' >"${SUDOERS_WHEEL_FILE}" &&
            chmod 440 "${SUDOERS_WHEEL_FILE}"
        # The marker is set as soon as the file exists, so post_test removes it even
        # when visudo below rejects the content (the file would otherwise survive as
        # an invalid drop-in that breaks sudo machine-wide).
        touch "${TEST_DIR}/sudoers_wheel_created"
        if [ ! -s "${SUDOERS_WHEEL_FILE}" ]; then
            LOG_ERROR "cannot write ${SUDOERS_WHEEL_FILE}, the %wheel precondition is missing"
            exit 1
        fi
        if ! visudo -c >"${TEST_DIR}/visudo-created.log" 2>&1; then
            LOG_ERROR "visudo -c rejected ${SUDOERS_WHEEL_FILE}: $(tr '\n' ' ' <"${TEST_DIR}/visudo-created.log")"
            exit 1
        fi
        LOG_INFO "visudo -c after creating ${SUDOERS_WHEEL_FILE}: $(tr '\n' ' ' <"${TEST_DIR}/visudo-created.log")"
    fi
    for user in "${SUDO_USER}" "${NOSUDO_USER}" "${WHEEL_USER}"; do
        if ! id -u "${user}" >/dev/null 2>&1; then
            useradd -m "${user}"
            printf '%s\n%s\n' "${TEST_PASS}" "${TEST_PASS}" | passwd "${user}" >"${TEST_DIR}/passwd_${user}.log" 2>&1
            passwd_rc=$?
            LOG_INFO "passwd ${user} rc=${passwd_rc}"
            if [ "${passwd_rc}" -ne 0 ]; then
                LOG_ERROR "cannot set the password of ${user}: $(cat "${TEST_DIR}/passwd_${user}.log")"
                exit 1
            fi
            shadow_hash=$(getent shadow "${user}" | cut -d: -f2)
            LOG_INFO "shadow hash of ${user}: prefix='${shadow_hash:0:3}' length=${#shadow_hash}"
            if [ -z "${shadow_hash}" ] || [ "${shadow_hash:0:1}" = "!" ]; then
                LOG_ERROR "password of ${user} was not stored: '${shadow_hash}'"
                exit 1
            fi
            touch "${TEST_DIR}/created_${user}"
        fi
    done
    # Record the wheel membership of pre-existing accounts before touching it, so
    # post_test can tell "this case added the membership" from "it was already there".
    for user in "${SUDO_USER}" "${NOSUDO_USER}" "${WHEEL_USER}"; do
        if [ ! -f "${TEST_DIR}/created_${user}" ] && id -nG "${user}" 2>/dev/null | grep -qw wheel; then
            touch "${TEST_DIR}/wheel_member_${user}"
        fi
    done
    usermod -aG wheel "${SUDO_USER}"
    usermod -aG wheel "${WHEEL_USER}"
    rm -f "${LIMITS_FILE}"
    LOG_INFO "End to prepare the test environment."
}

# wheel 成员集归一化：本用例会把自己的测试账号加进 wheel（其中 WHEEL_USER 在
# run_test 结束时仍然存在），直接逐字 diff 必然因"自己加的成员"而红。
# 判据本体不变：既有成员的增删必须为空。
function normalized_wheel() {
    local file=$1
    local drop="$2"
    awk -F: -v drop="${drop}" '
        BEGIN { n = split(drop, d, ","); for (i = 1; i <= n; i++) skip[d[i]] = 1 }
        {
            out = ""
            k = split($4, a, ",")
            for (i = 1; i <= k; i++) {
                if (a[i] != "" && !(a[i] in skip)) out = out (out == "" ? "" : ",") a[i]
            }
            print $1 ":" $2 ":" $3 ":" out
        }' "${file}"
}

function run_test() {
    LOG_INFO "Start to run test."

    # Expected result 1.1: a %wheel rule and a root rule exist in /etc/sudoers or a
    # drop-in, in the (ALL) or (ALL:ALL) runas form, and sudoers.d lists exactly the
    # pre-test baseline plus the precondition drop-in this case may have added.
    wheel_rule_rc=1
    has_sudoers_rule '%wheel' && wheel_rule_rc=0
    root_rule_rc=1
    has_sudoers_rule 'root' && root_rule_rc=0
    {
        cat "${TEST_DIR}/sudoers.d.bak"
        if [ -f "${TEST_DIR}/sudoers_wheel_created" ]; then
            basename "${SUDOERS_WHEEL_FILE}"
        fi
    } | sort >"${TEST_DIR}/sudoers.d.expected"
    ls -A /etc/sudoers.d 2>/dev/null | sort >"${TEST_DIR}/sudoers.d.actual"
    diff -q "${TEST_DIR}/sudoers.d.expected" "${TEST_DIR}/sudoers.d.actual" >/dev/null
    sudoers_d_rc=$?
    test "${wheel_rule_rc}" -eq 0 && test "${root_rule_rc}" -eq 0 && test "${sudoers_d_rc}" -eq 0
    CHECK_RESULT $? 0 0 "sudoers baseline mismatch: wheel=${wheel_rule_rc} root=${root_rule_rc} sudoers.d=${sudoers_d_rc} baseline='$(tr '\n' ' ' <"${TEST_DIR}/sudoers.d.bak")' actual='$(ls -A /etc/sudoers.d 2>/dev/null | tr '\n' ' ')'"

    # Expected result 1.2: wheel initially contains openruyi.
    getent group wheel | grep -qE ':openruyi(,|$)'
    CHECK_RESULT $? 0 0 "wheel is not the default group of openruyi: $(getent group wheel)"

    # Expected result 1.4: limits.d still matches the pre_test baseline. The old
    # "must be empty" criterion turned a distro that ships limits.d files into a
    # false red, and the snapshot taken in pre_test was never compared at all.
    ls -A /etc/security/limits.d >"${TEST_DIR}/limits.now" 2>/dev/null
    diff -q "${TEST_DIR}/limits.bak" "${TEST_DIR}/limits.now" >/dev/null
    CHECK_RESULT $? 0 0 "limits.d changed since pre_test: baseline='$(tr '\n' ' ' <"${TEST_DIR}/limits.bak")' now='$(tr '\n' ' ' <"${TEST_DIR}/limits.now")'"

    # Expected result 2: both users exist; only sudoer-test is in wheel.
    id -u "${SUDO_USER}" >/dev/null 2>&1 && id -u "${NOSUDO_USER}" >/dev/null 2>&1 &&
        id -u "${WHEEL_USER}" >/dev/null 2>&1 &&
        id -nG "${SUDO_USER}" | grep -qw wheel && ! id -nG "${NOSUDO_USER}" | grep -qw wheel &&
        id -nG "${WHEEL_USER}" | grep -qw wheel
    CHECK_RESULT $? 0 0 "test account/group state mismatch: $(id -nG "${SUDO_USER}") / $(id -nG "${NOSUDO_USER}")"

    # Expected result 3: sudoer-test escalates to uid 0.
    sudo_uid=$(printf '%s\n' "${TEST_PASS}" | runuser -u "${SUDO_USER}" -- sudo -S id -u 2>"${TEST_DIR}/sudo.log")
    test "${sudo_uid}" = "0"
    CHECK_RESULT $? 0 0 "sudoer-test could not escalate: uid='${sudo_uid}': $(cat "${TEST_DIR}/sudo.log")"

    # Expected result 4: nosudo-test is rejected by sudoers.
    printf '%s\n' "${TEST_PASS}" | runuser -u "${NOSUDO_USER}" -- sudo -S id >"${TEST_DIR}/nosudo.log" 2>&1
    nosudo_rc=$?
    LOG_INFO "nosudo-test sudo diagnostic: $(grep -miE 'not in the sudoers file|may not run sudo' "${TEST_DIR}/nosudo.log" | head -n 1)"
    test "${nosudo_rc}" -ne 0
    CHECK_RESULT $? 0 0 "nosudo-test escalation was not rejected, rc=${nosudo_rc}: $(cat "${TEST_DIR}/nosudo.log")"

    # Discriminator: root needs no password for su. Green here + red below means the
    # failure is authentication (hash/PAM), not the PAM stack or the limits file.
    su_root_out=$(su - "${SUDO_USER}" -c whoami 2>"${TEST_DIR}/su-root.log")
    su_root_rc=$?
    test "${su_root_rc}" -eq 0 && printf '%s\n' "${su_root_out}" | grep -qx "${SUDO_USER}"
    CHECK_RESULT $? 0 0 "root su to ${SUDO_USER} failed, rc=${su_root_rc}: $(tail -n 5 "${TEST_DIR}/su-root.log") out='${su_root_out}'"

    LOG_INFO "login.defs: $(grep -iE '^ENCRYPT_METHOD' /etc/login.defs 2>/dev/null || echo 'ENCRYPT_METHOD not set')"
    LOG_INFO "pam_unix: $(grep -n pam_unix /etc/pam.d/system-auth /etc/pam.d/system-auth-ac 2>/dev/null || echo 'no pam_unix in system-auth')"

    # Expected result 5: pam_wheel decides the expected direction, so the branch is
    # selected from /etc/pam.d/su instead of being preset for one distribution.
    # Evidence is logged verbatim before any assertion.
    LOG_INFO "/etc/pam.d/su: $(grep -nE 'pam_wheel|pam_unix' /etc/pam.d/su | tr '\n' ' ')"
    LOG_INFO "wheel group: $(getent group wheel)"
    if grep -qE '^[^#]*pam_wheel' /etc/pam.d/su; then
        # pam_wheel present: pam checks the caller's uid, so a non-wheel caller must
        # be rejected and a wheel member must be admitted.
        LOG_INFO "pam_wheel branch selected: a non-wheel user must be rejected, a wheel member must be admitted."
        # Without the %wheel rule the branch cannot reach its verdict, so it must
        # be reported as not covered instead of being counted as a pass.
        if ! has_sudoers_rule '%wheel'; then
            LOG_ERROR "pam_wheel branch not covered: no %wheel rule in /etc/sudoers or /etc/sudoers.d"
            exit 1
        fi
        printf '%s\n' "${TEST_PASS}" |
            runuser -u "${NOSUDO_USER}" -- script -qec "su - ${SUDO_USER} -c whoami" /dev/null >"${TEST_DIR}/su-nowheel.log" 2>&1
        su_nowheel_rc=$?
        test "${su_nowheel_rc}" -ne 0 && ! grep -qx "${SUDO_USER}" "${TEST_DIR}/su-nowheel.log"
        CHECK_RESULT $? 0 0 "pam_wheel admitted the non-wheel caller ${NOSUDO_USER}, rc=${su_nowheel_rc}: $(tail -n 5 "${TEST_DIR}/su-nowheel.log")"
        # The password is delayed one beat: under `script -qec` su may flush its input
        # queue before the prompt, which would drop an immediately piped password.
        ( sleep 1; printf '%s\n' "${TEST_PASS}" ) |
            runuser -u "${WHEEL_USER}" -- script -qec "su - ${SUDO_USER} -c whoami" /dev/null >"${TEST_DIR}/su.log" 2>&1
        su_rc=$?
        test "${su_rc}" -eq 0 && grep -qw "${SUDO_USER}" "${TEST_DIR}/su.log"
        CHECK_RESULT $? 0 0 "pam_wheel refused the wheel member ${WHEEL_USER}, rc=${su_rc}: $(tail -n 5 "${TEST_DIR}/su.log")"
    else
        # No pam_wheel: su makes no wheel distinction, so the correct target password
        # must be admitted and a wrong one must be rejected.
        LOG_INFO "no-pam_wheel branch selected: no wheel distinction; the correct password must be admitted, a wrong one rejected."
        ( sleep 1; printf '%s\n' "${TEST_PASS}" ) |
            runuser -u "${WHEEL_USER}" -- script -qec "su - ${SUDO_USER} -c whoami" /dev/null >"${TEST_DIR}/su.log" 2>&1
        su_rc=$?
        test "${su_rc}" -eq 0 && grep -qw "${SUDO_USER}" "${TEST_DIR}/su.log"
        CHECK_RESULT $? 0 0 "su did not switch to ${SUDO_USER}, rc=${su_rc}: $(tail -n 5 "${TEST_DIR}/su.log")"
        # Without this negative case a passing su only proves the target exists, not
        # that PAM read the password at all.
        printf '%s\n' 'WrongPass@1' |
            runuser -u "${WHEEL_USER}" -- script -qec "su - ${SUDO_USER} -c whoami" /dev/null >"${TEST_DIR}/su-bad.log" 2>&1
        su_bad_rc=$?
        LOG_INFO "su wrong-password diagnostic: $(grep -mi 'authentication failure' "${TEST_DIR}/su-bad.log" | head -n 1)"
        test "${su_bad_rc}" -ne 0 && ! grep -qw "${SUDO_USER}" "${TEST_DIR}/su-bad.log"
        CHECK_RESULT $? 0 0 "su accepted a wrong password, rc=${su_bad_rc}: $(tail -n 5 "${TEST_DIR}/su-bad.log")"
    fi

    # Expected result 6.1: record the original soft/hard nofile limits.
    original_limits=$(runuser -u "${NOSUDO_USER}" -- sh -c 'ulimit -Sn; ulimit -Hn')
    soft_original=$(printf '%s\n' "${original_limits}" | sed -n 1p)
    hard_original=$(printf '%s\n' "${original_limits}" | sed -n 2p)
    test -n "${soft_original}" && test -n "${hard_original}"
    CHECK_RESULT $? 0 0 "cannot read original nofile limits: '${original_limits}'"

    # Expected result 6.2: the limits file is created.
    echo "${NOSUDO_USER} hard nofile 512" >"${LIMITS_FILE}"
    test -s "${LIMITS_FILE}"
    CHECK_RESULT $? 0 0 "limits file ${LIMITS_FILE} was not created"

    # Expected result 6.3: a new session gets 512 for both soft and hard limits.
    limited=$(runuser -u "${NOSUDO_USER}" -- sh -c 'ulimit -Sn; ulimit -Hn')
    test "$(printf '%s\n' "${limited}" | sed -n 1p)" = "512" &&
        test "$(printf '%s\n' "${limited}" | sed -n 2p)" = "512"
    CHECK_RESULT $? 0 0 "pam_limits not applied: '${limited}'"

    # Expected result 6.4: the limits file is removed.
    rm -f "${LIMITS_FILE}"
    test ! -e "${LIMITS_FILE}"
    CHECK_RESULT $? 0 0 "limits file ${LIMITS_FILE} was not removed"

    # Expected result 6.5: a new session is back to the original limits.
    restored=$(runuser -u "${NOSUDO_USER}" -- sh -c 'ulimit -Sn; ulimit -Hn')
    test "$(printf '%s\n' "${restored}" | sed -n 1p)" = "${soft_original}" &&
        test "$(printf '%s\n' "${restored}" | sed -n 2p)" = "${hard_original}"
    CHECK_RESULT $? 0 0 "limits were not restored: '${restored}' original='${original_limits}'"

    # Expected result 7: the accounts this case created are gone, accounts that
    # already existed stay, and sudoers/wheel are unchanged.
    created_sudo_state=0
    if [ -f "${TEST_DIR}/created_${SUDO_USER}" ]; then
        created_sudo_state=1
        userdel -rf "${SUDO_USER}" >/dev/null 2>&1
        rm -f "${TEST_DIR}/created_${SUDO_USER}"
    fi
    diff -q "${TEST_DIR}/sudoers.bak" /etc/sudoers >/dev/null
    sudoers_rc=$?
    getent group wheel >"${TEST_DIR}/wheel.after"
    normalized_wheel "${TEST_DIR}/wheel.after" "${SUDO_USER},${WHEEL_USER}" >"${TEST_DIR}/wheel.after.norm"
    normalized_wheel "${TEST_DIR}/wheel.bak" "${SUDO_USER},${WHEEL_USER}" >"${TEST_DIR}/wheel.bak.norm"
    diff -q "${TEST_DIR}/wheel.bak.norm" "${TEST_DIR}/wheel.after.norm" >/dev/null
    wheel_rc=$?
    if [ "${created_sudo_state}" -eq 1 ]; then
        id -u "${SUDO_USER}" >/dev/null 2>&1 && final_user_ok=0 || final_user_ok=1
    else
        id -u "${SUDO_USER}" >/dev/null 2>&1 && final_user_ok=1 || final_user_ok=0
    fi
    test "${sudoers_rc}" -eq 0 && test "${wheel_rc}" -eq 0 && test "${final_user_ok}" -eq 1 &&
        test ! -e "${LIMITS_FILE}"
    CHECK_RESULT $? 0 0 "final state mismatch: sudoers=${sudoers_rc} wheel=${wheel_rc}"
    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -f "${LIMITS_FILE}"
    if [ -f "${TEST_DIR}/sudoers_wheel_created" ]; then
        rm -f "${SUDOERS_WHEEL_FILE}"
        LOG_INFO "removed the precondition ${SUDOERS_WHEEL_FILE}"
    fi
    diff -q "${TEST_DIR}/sudoers.bak" /etc/sudoers >/dev/null 2>&1 || cp -f "${TEST_DIR}/sudoers.bak" /etc/sudoers
    # Clean-guest self-proof: after removing the precondition the sudoers tree
    # must be byte-for-byte what pre_test snapshotted. A mismatch is a cleanup
    # failure, so it is logged as an error and turned into a non-zero exit.
    restore_rc=0
    if [ -f "${TEST_DIR}/sudoers.d.bak" ] && [ -f "${TEST_DIR}/sudoers.lines.bak" ]; then
        ls -A /etc/sudoers.d >"${TEST_DIR}/sudoers.d.after" 2>/dev/null
        if ! diff -q "${TEST_DIR}/sudoers.d.bak" "${TEST_DIR}/sudoers.d.after" >/dev/null; then
            LOG_ERROR "sudoers state not restored: sudoers.d='$(tr '\n' ' ' <"${TEST_DIR}/sudoers.d.after")' expected='$(tr '\n' ' ' <"${TEST_DIR}/sudoers.d.bak")'"
            restore_rc=1
        fi
        sudoers_lines_now=$(grep -c . /etc/sudoers)
        if [ "${sudoers_lines_now}" != "$(cat "${TEST_DIR}/sudoers.lines.bak")" ]; then
            LOG_ERROR "sudoers state not restored: /etc/sudoers has ${sudoers_lines_now} non-empty lines, expected $(cat "${TEST_DIR}/sudoers.lines.bak")"
            restore_rc=1
        fi
    fi
    for user in "${SUDO_USER}" "${NOSUDO_USER}" "${WHEEL_USER}"; do
        if [ -f "${TEST_DIR}/created_${user}" ]; then
            if id -u "${user}" >/dev/null 2>&1 && ! userdel -rf "${user}" >/dev/null 2>&1; then
                LOG_ERROR "failed to remove test user ${user}"
                restore_rc=1
            fi
        elif [ ! -f "${TEST_DIR}/wheel_member_${user}" ]; then
            # Only drop membership this case added; an account that was already in
            # wheel keeps it.
            gpasswd -d "${user}" wheel >/dev/null 2>&1
        fi
    done
    # limits.d must be back to the pre_test snapshot; a leftover file would change
    # every later login on this machine.
    if [ -f "${TEST_DIR}/limits.bak" ]; then
        ls -A /etc/security/limits.d >"${TEST_DIR}/limits.after" 2>/dev/null
        if ! diff -q "${TEST_DIR}/limits.bak" "${TEST_DIR}/limits.after" >/dev/null; then
            LOG_ERROR "limits.d state not restored: now='$(tr '\n' ' ' <"${TEST_DIR}/limits.after")' expected='$(tr '\n' ' ' <"${TEST_DIR}/limits.bak")'"
            restore_rc=1
        fi
    fi
    rm -rf "${TEST_DIR}"
    DNF_REMOVE 1
    LOG_INFO "End to restore the test environment."
    if [ "${restore_rc:-0}" -ne 0 ]; then
        exit "${restore_rc}"
    fi
}

main "$@"
