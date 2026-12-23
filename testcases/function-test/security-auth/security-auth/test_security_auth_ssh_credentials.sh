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
# @Desc      :   SSH credential policy, key auth and host key verification
# @TC        :   TC-TR-0013-02
# @Upstream  :   testcases/functional/security-auth/TC-TR-0013-02.md
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

TEST_DIR="/tmp/oe_test_security_auth_ssh"
TEST_USER="openruyi"
TEST_PASS="SshRuyi@123"
SSH_OPTS="-o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=10"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    DNF_INSTALL "openssh-server openssh-clients sshpass"
    DNF_INSTALL "diffutils"
    rpm -q diffutils >/dev/null 2>&1
    CHECK_RESULT $? 0 0 "diffutils is required for this case's comparisons but it is not installed"
    LOG_INFO "diff: $(command -v diff) $(diff --version | head -n 1)"
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    if [ "$(id -u)" -ne 0 ]; then
        # Non-root cannot prepare users or restart sshd; that is a failure of this
        # run, not an environment verdict.
        LOG_ERROR "this case must run as root; current uid=$(id -u)"
        exit 1
    fi
    if ! id -u "${TEST_USER}" >/dev/null 2>&1; then
        # openruyi is the image's default user; its absence is a product defect.
        LOG_ERROR "the default user ${TEST_USER} is missing: the ssh credential checks cannot run"
        exit 1
    fi
    systemctl start sshd >"${TEST_DIR}/sshd-start.log" 2>&1
    sshd_start_rc=$?
    if [ "${sshd_start_rc}" -ne 0 ] || [ "$(systemctl is-active sshd 2>/dev/null)" != "active" ]; then
        LOG_ERROR "openssh-server is installed but sshd did not become active (start rc=${sshd_start_rc}): $(tail -n 3 "${TEST_DIR}/sshd-start.log" | tr '\n' ' ')"
        exit 1
    fi
    grep -E "^${TEST_USER}:" /etc/shadow >"${TEST_DIR}/shadow.bak"
    if [ ! -s "${TEST_DIR}/shadow.bak" ]; then
        LOG_ERROR "cannot snapshot the shadow entry of ${TEST_USER}"
        exit 1
    fi
    echo "${TEST_USER}:${TEST_PASS}" | chpasswd
    if [ $? -ne 0 ]; then
        LOG_ERROR "chpasswd failed for ${TEST_USER}"
        exit 1
    fi
    USER_HOME=$(getent passwd "${TEST_USER}" | cut -d: -f6)
    mkdir -p "${USER_HOME}/.ssh"
    touch "${USER_HOME}/.ssh/authorized_keys"
    chown -R "${TEST_USER}" "${USER_HOME}/.ssh"
    cp -f "${USER_HOME}/.ssh/authorized_keys" "${TEST_DIR}/authorized_keys.bak"
    ssh-keygen -t ed25519 -N '' -f "${TEST_DIR}/key1" >/dev/null 2>&1
    ssh-keygen -t ed25519 -N '' -f "${TEST_DIR}/key2" >/dev/null 2>&1
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."
    authorized_keys="${USER_HOME}/.ssh/authorized_keys"
    sshd_config=$(sshd -T 2>"${TEST_DIR}/sshd-T.err")
    sshd_t_rc=$?

    # Expected result 1: password/pubkey auth enabled, root key-only, MaxAuthTries 6.
    # `sshd -T` prints the keyword in its own CamelCase (179: `MaxAuthTries 6`,
    # `PermitRootLogin prohibit-password`, `PubkeyAuthentication yes`), so the
    # whole match is case-insensitive, not just the key side. The diagnostic grep
    # gets the same flag: without it the message was an empty `sshd policy
    # mismatch: ` on exactly the run that failed.
    test "${sshd_t_rc}" -eq 0 &&
        printf '%s\n' "${sshd_config}" | grep -qxi "passwordauthentication yes" &&
        printf '%s\n' "${sshd_config}" | grep -qxi "pubkeyauthentication yes" &&
        printf '%s\n' "${sshd_config}" | grep -qxiE "permitrootlogin (prohibit-password|without-password)" &&
        printf '%s\n' "${sshd_config}" | grep -qxi "maxauthtries 6"
    CHECK_RESULT $? 0 0 "sshd policy mismatch (sshd -T rc=${sshd_t_rc}): $(printf '%s\n' "${sshd_config}" | grep -iE 'passwordauthentication|pubkeyauthentication|permitrootlogin|maxauthtries')"

    # Expected result 2: a valid password logs in and whoami is openruyi.
    login_name=$(sshpass -p "${TEST_PASS}" ssh ${SSH_OPTS} "${TEST_USER}@127.0.0.1" whoami 2>"${TEST_DIR}/valid.log")
    valid_rc=$?
    test "${valid_rc}" -eq 0 && test "${login_name}" = "${TEST_USER}"
    CHECK_RESULT $? 0 0 "valid password login failed: rc=${valid_rc} whoami='${login_name}': $(cat "${TEST_DIR}/valid.log")"

    # Expected result 3: a wrong password is denied. sshpass exits 5 when it hands
    # over a password the server rejects (179: `rc=5: ... Permission denied, please
    # try again.`); 255 is ssh's own auth failure, which sshpass replaces. The
    # criterion is therefore "non-zero and Permission denied", and the measured rc
    # is printed so a future exit-code change is visible instead of guessed.
    sshpass -p "WrongPass@1" ssh ${SSH_OPTS} "${TEST_USER}@127.0.0.1" true >"${TEST_DIR}/wrong.log" 2>&1
    wrong_rc=$?
    test "${wrong_rc}" -ne 0 && grep -qi "Permission denied" "${TEST_DIR}/wrong.log"
    CHECK_RESULT $? 0 0 "wrong password was not denied as expected: rc=${wrong_rc}: $(cat "${TEST_DIR}/wrong.log")"

    # Expected result 4: a non-existent user is denied (sshpass rc != 0, see 3).
    sshpass -p "WrongPass@1" ssh ${SSH_OPTS} "no-such-user-xyz@127.0.0.1" true >"${TEST_DIR}/nouser.log" 2>&1
    nouser_rc=$?
    test "${nouser_rc}" -ne 0 && grep -qi "Permission denied" "${TEST_DIR}/nouser.log"
    CHECK_RESULT $? 0 0 "unknown user was not denied as expected: rc=${nouser_rc}: $(cat "${TEST_DIR}/nouser.log")"

    # Expected result 5: root password login is denied (sshpass rc != 0, see 3).
    sshpass -p "x" ssh ${SSH_OPTS} -o PreferredAuthentications=password -o PubkeyAuthentication=no \
        root@127.0.0.1 true >"${TEST_DIR}/root.log" 2>&1
    root_rc=$?
    test "${root_rc}" -ne 0 && grep -qi "Permission denied" "${TEST_DIR}/root.log"
    CHECK_RESULT $? 0 0 "root password login was not denied as expected: rc=${root_rc}: $(cat "${TEST_DIR}/root.log")"

    # Expected result 6: the registered key logs in and an unregistered key is denied.
    cat "${TEST_DIR}/key1.pub" >>"${authorized_keys}"
    registered_name=$(ssh -i "${TEST_DIR}/key1" ${SSH_OPTS} -o BatchMode=yes "${TEST_USER}@127.0.0.1" whoami 2>"${TEST_DIR}/key1.log")
    key1_rc=$?
    ssh -i "${TEST_DIR}/key2" ${SSH_OPTS} -o BatchMode=yes -o PreferredAuthentications=publickey \
        "${TEST_USER}@127.0.0.1" true >"${TEST_DIR}/key2.log" 2>&1
    key2_rc=$?
    test "${key1_rc}" -eq 0 && test "${registered_name}" = "${TEST_USER}" &&
        test "${key2_rc}" -eq 255 && grep -qi "Permission denied" "${TEST_DIR}/key2.log"
    CHECK_RESULT $? 0 0 "key authentication mismatch: registered_rc=${key1_rc} whoami='${registered_name}' unregistered_rc=${key2_rc}"

    # Expected result 7: a tampered host key is rejected. "Rejected" means ssh
    # failed (rc != 0) *and* one of the rejection texts is in the log. The
    # kex-stage text joins the set because OpenSSH 9.x can abort before the host
    # key check with `kex_exchange_identification`. A control connection over the
    # same path with the real host key (keyscan output as known_hosts) proves the
    # failure above is verification, not a dead sshd or a filtered port: it must
    # come back with rc=0.
    ssh-keyscan 127.0.0.1 >"${TEST_DIR}/keyscan.log" 2>"${TEST_DIR}/keyscan.err"
    keyscan_rc=$?
    host_line=$(awk 'NR==1 {print $1" "$2}' "${TEST_DIR}/keyscan.log")
    host_type=$(awk 'NR==1 {print $2}' "${TEST_DIR}/keyscan.log")
    test "${keyscan_rc}" -eq 0 && test -n "${host_line}" && test -n "${host_type}"
    CHECK_RESULT $? 0 0 "ssh-keyscan did not return the host key, the tampered-host-key check has no baseline (rc=${keyscan_rc}): $(cat "${TEST_DIR}/keyscan.err")"
    ssh-keygen -t "${host_type}" -N '' -f "${TEST_DIR}/fakehost" >/dev/null 2>&1
    fake_key=$(awk '{print $2}' "${TEST_DIR}/fakehost.pub")
    printf '%s %s\n' "${host_line}" "${fake_key}" >"${TEST_DIR}/known_hosts_test"
    cp -f "${TEST_DIR}/keyscan.log" "${TEST_DIR}/known_hosts_control"
    ssh -o StrictHostKeyChecking=yes -o UserKnownHostsFile="${TEST_DIR}/known_hosts_test" \
        -o BatchMode=yes "${TEST_USER}@127.0.0.1" true >"${TEST_DIR}/hostkey.log" 2>&1
    hostkey_rc=$?
    hostkey_hit=""
    if [ "${hostkey_rc}" -ne 0 ]; then
        hostkey_hit=$(grep -iE 'kex_exchange_identification|Host key verification failed|REMOTE HOST IDENTIFICATION HAS CHANGED' "${TEST_DIR}/hostkey.log" | head -n 1)
    fi
    # The control connection must succeed once, otherwise result 7 can never pass
    # (a batch-mode probe only offers publickey, so a machine without a key for
    # ${TEST_USER} fails here regardless of host-key handling). Approach used:
    # password auth with the same credentials result 2 already proved work.
    LOG_INFO "control probe: password auth (no BatchMode), user=${TEST_USER}, known_hosts=${TEST_DIR}/known_hosts_control"
    sshpass -p "${TEST_PASS}" ssh -o StrictHostKeyChecking=yes \
        -o UserKnownHostsFile="${TEST_DIR}/known_hosts_control" \
        -o ConnectTimeout=10 -o NumberOfPasswordPrompts=1 \
        -o PreferredAuthentications=password -o PubkeyAuthentication=no \
        "${TEST_USER}@127.0.0.1" true >"${TEST_DIR}/hostkey-control.log" 2>&1
    control_rc=$?
    if [ "${control_rc}" -ne 0 ]; then
        LOG_ERROR "control connection failed: rc=${control_rc} stderr=$(tr '\n' ' ' <"${TEST_DIR}/hostkey-control.log" | cut -c1-120)"
    fi
    test "${hostkey_rc}" -ne 0 && [ -n "${hostkey_hit}" ] && test "${control_rc}" -eq 0
    CHECK_RESULT $? 0 0 "tampered host key was not rejected: rc=${hostkey_rc} hit='$(printf '%s' "${hostkey_hit}" | cut -c1-120)' control_rc=${control_rc}"

    # Expected result 8: auth logs contain one success and all three failure classes.
    journalctl -u sshd --since '-15 min' --no-pager >"${TEST_DIR}/auth.log" 2>/dev/null
    if [ ! -s "${TEST_DIR}/auth.log" ]; then
        cat /var/log/auth.log /var/log/secure >"${TEST_DIR}/auth.log" 2>/dev/null
    fi
    grep -q "Accepted password for ${TEST_USER}" "${TEST_DIR}/auth.log" &&
        grep -q "Failed password for ${TEST_USER}" "${TEST_DIR}/auth.log" &&
        grep -q "Failed password for invalid user" "${TEST_DIR}/auth.log" &&
        grep -q "Failed password for root" "${TEST_DIR}/auth.log"
    CHECK_RESULT $? 0 0 "auth log does not cover success and all failure classes: $(grep -E 'Accepted|Failed' "${TEST_DIR}/auth.log" | tail -n 5)"

    # Expected result 9: test files are removed and authorized_keys matches the baseline.
    grep -vFf "${TEST_DIR}/key1.pub" "${authorized_keys}" >"${TEST_DIR}/authorized_keys.restored"
    cp -f "${TEST_DIR}/authorized_keys.restored" "${authorized_keys}"
    rm -f "${TEST_DIR}/key1" "${TEST_DIR}/key1.pub" "${TEST_DIR}/key2" "${TEST_DIR}/key2.pub" \
        "${TEST_DIR}/known_hosts_test" "${TEST_DIR}/known_hosts_control" "${TEST_DIR}/fakehost" "${TEST_DIR}/fakehost.pub"
    diff -q "${TEST_DIR}/authorized_keys.bak" "${authorized_keys}" >/dev/null
    diff_rc=$?
    test "${diff_rc}" -eq 0 && test ! -e "${TEST_DIR}/key1" && test ! -e "${TEST_DIR}/known_hosts_test"
    CHECK_RESULT $? 0 0 "authorized_keys differs from baseline or key files remain, diff=${diff_rc}"
    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    if [ -n "${USER_HOME:-}" ] && [ -f "${TEST_DIR}/authorized_keys.bak" ]; then
        cp -f "${TEST_DIR}/authorized_keys.bak" "${USER_HOME}/.ssh/authorized_keys"
        chown "${TEST_USER}" "${USER_HOME}/.ssh/authorized_keys"
    fi
    if [ -s "${TEST_DIR}/shadow.bak" ]; then
        usermod -p "$(cut -d: -f2 "${TEST_DIR}/shadow.bak")" "${TEST_USER}"
    fi
    rm -rf "${TEST_DIR}"
    DNF_REMOVE 1
    LOG_INFO "End to restore the test environment."
}

main "$@"
