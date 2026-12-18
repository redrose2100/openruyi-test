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
# @Desc      :   a user changes its own password; other users stay protected
# @TC        :   TC-TR-0008-01
# @Upstream  :   testcases/functional/system/TC-TR-0008-01.md
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

TEST_DIR="/tmp/oe_test_system_passwd"
TEST_USER="openruyi"
OTHER_USER="ruyi-pwtest"
OLD_PASS="OldRuyi@123"
NEW_PASS="NewRuyi@456"
OTHER_PASS="OtherRuyi@789"
SSH_OPTS="-tt -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=10"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    DNF_INSTALL "openssh-server openssh-clients sshpass"
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    chmod 700 "${TEST_DIR}"
    if [ "$(id -u)" -ne 0 ]; then
        LOG_WARN "skip: this case must run as root to prepare users and sshd"
        exit 255
    fi
    if ! id -u "${TEST_USER}" >/dev/null 2>&1; then
        LOG_WARN "skip: user ${TEST_USER} does not exist"
        exit 255
    fi
    systemctl start sshd >/dev/null 2>&1
    if ! systemctl is-active sshd >/dev/null 2>&1; then
        LOG_WARN "skip: sshd is not running"
        exit 255
    fi
    # The three ssh logins below need password authentication, and this image's stock
    # sshd config does not allow it. That is a precondition this case can establish, so
    # it is set here instead of skipping on it; the drop-in is idempotent and removed in
    # post_test. sshd -T is the verdict on whether the drop-in actually took effect.
    mkdir -p /etc/ssh/sshd_config.d
    printf 'PasswordAuthentication yes\nUsePAM yes\n' >/etc/ssh/sshd_config.d/99-openruyi-test.conf
    systemctl restart sshd
    if ! sshd -T 2>/dev/null | grep -qx "passwordauthentication yes"; then
        # The drop-in was written and sshd restarted, so a config that still refuses password
        # authentication is a failure of this case's own precondition, not the environment's.
        # The four lines below are the evidence needed to tell a wrong sshd verdict from the
        # hash-method mismatch (yescrypt vs crypt(3) DES) this case exposes elsewhere.
        LOG_INFO "passwd -S: $(passwd -S "${TEST_USER}" 2>&1)"
        LOG_INFO "shadow hash prefix: $(getent shadow "${TEST_USER}" 2>/dev/null | cut -d: -f2 | cut -c1-3)"
        LOG_INFO "login.defs encrypt: $(grep -i '^ENCRYPT_METHOD' /etc/login.defs 2>&1 | tr '\n' '|')"
        LOG_INFO "su stderr: $(tail -n 20 "${TEST_DIR}"/*.log 2>/dev/null | tr '\n' '|')"
        LOG_ERROR "sshd still does not allow password authentication after drop-in /etc/ssh/sshd_config.d/99-openruyi-test.conf: $(sshd -T 2>/dev/null | grep -i passwordauth)"
        exit 1
    fi
    grep -E "^${TEST_USER}:" /etc/shadow >"${TEST_DIR}/openruyi.shadow.bak"
    echo "${TEST_USER}:${OLD_PASS}" | chpasswd
    if ! id -u "${OTHER_USER}" >/dev/null 2>&1; then
        useradd -m "${OTHER_USER}"
        echo "${OTHER_USER}:${OTHER_PASS}" | chpasswd
        touch "${TEST_DIR}/other_user_created"
    fi
    grep -E "^${OTHER_USER}:" /etc/shadow >"${TEST_DIR}/other.shadow.bak"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    # Expected result 1: passwd changes the current user's password without error.
    printf '%s\n%s\n%s\n' "${OLD_PASS}" "${NEW_PASS}" "${NEW_PASS}" |
        sshpass -p "${OLD_PASS}" ssh ${SSH_OPTS} "${TEST_USER}@localhost" passwd \
        >"${TEST_DIR}/passwd.log" 2>&1
    passwd_rc=$?
    test "${passwd_rc}" -eq 0 && grep -qiE "updated successfully|password changed" "${TEST_DIR}/passwd.log"
    CHECK_RESULT $? 0 0 "passwd failed for ${TEST_USER}, rc=${passwd_rc}: $(cat "${TEST_DIR}/passwd.log")"

    # Expected result 2: the old password is rejected with Permission denied.
    sshpass -p "${OLD_PASS}" ssh ${SSH_OPTS} "${TEST_USER}@localhost" true >"${TEST_DIR}/old.log" 2>&1
    old_rc=$?
    test "${old_rc}" -ne 0 && grep -qi "Permission denied" "${TEST_DIR}/old.log"
    CHECK_RESULT $? 0 0 "old password still accepted, rc=${old_rc}: $(cat "${TEST_DIR}/old.log")"

    # Expected result 3: the new password logs in and can run commands.
    login_name=$(sshpass -p "${NEW_PASS}" ssh ${SSH_OPTS} "${TEST_USER}@localhost" whoami 2>"${TEST_DIR}/new.log")
    new_rc=$?
    test "${new_rc}" -eq 0 && test "${login_name}" = "${TEST_USER}"
    CHECK_RESULT $? 0 0 "new password login failed, rc=${new_rc} whoami='${login_name}': $(cat "${TEST_DIR}/new.log")"

    # Expected result 4: changing another user's password is denied and that hash is unchanged.
    runuser -u "${TEST_USER}" -- passwd "${OTHER_USER}" >"${TEST_DIR}/other.log" 2>&1 </dev/null
    other_rc=$?
    other_now=$(grep -E "^${OTHER_USER}:" /etc/shadow)
    other_before=$(cat "${TEST_DIR}/other.shadow.bak")
    test "${other_rc}" -ne 0 &&
        grep -qiE "may not (view or modify|change) password" "${TEST_DIR}/other.log" &&
        test "${other_now}" = "${other_before}"
    CHECK_RESULT $? 0 0 "other-user password change was not denied as expected, rc=${other_rc}: $(cat "${TEST_DIR}/other.log")"
    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    if [ -s "${TEST_DIR}/openruyi.shadow.bak" ]; then
        usermod -p "$(cut -d: -f2 "${TEST_DIR}/openruyi.shadow.bak")" "${TEST_USER}"
    fi
    if [ -f "${TEST_DIR}/other_user_created" ]; then
        userdel -rf "${OTHER_USER}" >/dev/null 2>&1
    fi
    [ -f /etc/ssh/sshd_config.d/99-openruyi-test.conf ] && rm -f /etc/ssh/sshd_config.d/99-openruyi-test.conf && systemctl restart sshd >/dev/null 2>&1
    rm -rf "${TEST_DIR}"
    DNF_REMOVE 1
    LOG_INFO "End to restore the test environment."
}

main "$@"
