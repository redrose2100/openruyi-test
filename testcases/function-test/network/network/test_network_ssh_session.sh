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
# @Desc      :   interactive SSH shell, file operations and key credentials
# @TC        :   TC-TR-0012-01
# @Upstream  :   testcases/functional/network/TC-TR-0012-01.md
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

TEST_DIR="/tmp/oe_test_network_ssh"
TEST_USER="openruyi"
TEST_PASS="NetSsh@123"
SSH_OPTS="-o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=10"

# `ssh -tt` 的转录里混着 shell 集成用的 OSC（\E]3008;…\E\\）和 bracketed
# paste 等 CSI（\E[?2004l），它们会粘在真实输出行上；断言前先剥掉。
clean_pty_output() {
    sed -E $'s/\x1b\\][0-9]+;[^\x1b]*\x1b\\\\//g; s/\x1b\\][0-9]+;[^\x07]*\x07//g; s/\x1b\\[[0-9;?]*[a-zA-Z]//g' "$1"
}

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    DNF_INSTALL "openssh-server openssh-clients sshpass"
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    if [ "$(id -u)" -ne 0 ] || ! id -u "${TEST_USER}" >/dev/null 2>&1; then
        LOG_WARN "skip: root and user ${TEST_USER} are required"
        exit 255
    fi
    systemctl start sshd >/dev/null 2>&1
    if [ "$(systemctl is-active sshd 2>/dev/null)" != "active" ]; then
        LOG_WARN "skip: sshd is not running"
        exit 255
    fi
    grep -E "^${TEST_USER}:" /etc/shadow >"${TEST_DIR}/shadow.bak"
    echo "${TEST_USER}:${TEST_PASS}" | chpasswd
    USER_HOME=$(getent passwd "${TEST_USER}" | cut -d: -f6)
    mkdir -p "${USER_HOME}/.ssh"
    touch "${USER_HOME}/.ssh/authorized_keys"
    chown -R "${TEST_USER}" "${USER_HOME}/.ssh"
    cp -f "${USER_HOME}/.ssh/authorized_keys" "${TEST_DIR}/authorized_keys.bak"
    baseline_lines=$(wc -l <"${TEST_DIR}/authorized_keys.bak")
    ssh-keygen -t ed25519 -N '' -f "${TEST_DIR}/key" >/dev/null 2>&1
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."
    authorized_keys="${USER_HOME}/.ssh/authorized_keys"

    # Expected result 1: an interactive login shows the openruyi prompt.
    sshpass -p "${TEST_PASS}" ssh -tt ${SSH_OPTS} "${TEST_USER}@localhost" >"${TEST_DIR}/session.log" 2>&1 <<'EOF'
whoami
pwd
echo "flags=$-"
tty
echo tc-file-data > tc-file.txt
cat tc-file.txt
rm -f tc-file.txt
test ! -e tc-file.txt && echo FILE_DELETED
exit
EOF
session_rc=$?
    clean_pty_output "${TEST_DIR}/session.log" | tr -d '\r' >"${TEST_DIR}/session.clean"
    grep -q "\[${TEST_USER}@" "${TEST_DIR}/session.clean"
    CHECK_RESULT $? 0 0 "interactive prompt missing, rc=${session_rc}: $(tail -n 10 "${TEST_DIR}/session.clean")"

    # Expected result 2a: whoami prints openruyi.
    grep -qx "${TEST_USER}" "${TEST_DIR}/session.clean"
    CHECK_RESULT $? 0 0 "whoami output mismatch: $(grep -v '^$' "${TEST_DIR}/session.clean" | head -n 5)"

    # Expected result 2b: pwd prints /home/openruyi.
    grep -qx "/home/${TEST_USER}" "${TEST_DIR}/session.clean"
    CHECK_RESULT $? 0 0 "pwd output mismatch: $(grep -E '^/' "${TEST_DIR}/session.clean" | head -n 3)"

    # Expected result 2c: shell flags contain the interactive marker i.
    grep -qE '^flags=.*i.*$' "${TEST_DIR}/session.clean"
    CHECK_RESULT $? 0 0 "interactive flag is missing: $(grep '^flags=' "${TEST_DIR}/session.clean")"

    # Expected result 2d: tty reports a pseudo terminal.
    grep -qE '^/dev/pts/[0-9]+$' "${TEST_DIR}/session.clean"
    CHECK_RESULT $? 0 0 "tty output is not a pseudo terminal: $(grep -E 'pts|not a tty' "${TEST_DIR}/session.clean")"

    # Expected result 3: the file was written, read and removed with no residue.
    residue=$(sshpass -p "${TEST_PASS}" ssh ${SSH_OPTS} "${TEST_USER}@localhost" \
        'test ! -e tc-file.txt && echo NO_RESIDUE' 2>/dev/null)
    test "$(grep -c 'tc-file-data' "${TEST_DIR}/session.clean")" -ge 1 &&
        grep -q "FILE_DELETED" "${TEST_DIR}/session.clean" && test "${residue}" = "NO_RESIDUE"
    CHECK_RESULT $? 0 0 "file operation mismatch: residue='${residue}': $(tail -n 8 "${TEST_DIR}/session.clean")"

    # Expected result 4: exit prints logout and the session ends immediately.
    test "${session_rc}" -eq 0 && grep -qi "logout" "${TEST_DIR}/session.clean"
    CHECK_RESULT $? 0 0 "session did not exit cleanly, rc=${session_rc}: $(tail -n 5 "${TEST_DIR}/session.clean")"

    # Expected result 5: a second connection succeeds and runs commands.
    reconnect=$(sshpass -p "${TEST_PASS}" ssh ${SSH_OPTS} "${TEST_USER}@localhost" 'echo RECONNECT_OK' 2>/dev/null)
    test "${reconnect}" = "RECONNECT_OK"
    CHECK_RESULT $? 0 0 "reconnect failed: '${reconnect}'"

    # Expected result 6: a wrong password is rejected with Permission denied.
    sshpass -p "WrongNet@1" ssh ${SSH_OPTS} "${TEST_USER}@localhost" true >"${TEST_DIR}/wrong.log" 2>&1
    wrong_rc=$?
    test "${wrong_rc}" -ne 0 && grep -qi "Permission denied" "${TEST_DIR}/wrong.log"
    CHECK_RESULT $? 0 0 "wrong password was not rejected: rc=${wrong_rc}: $(cat "${TEST_DIR}/wrong.log")"

    # Expected result 7: the installed temp key logs in as openruyi.
    cat "${TEST_DIR}/key.pub" >>"${authorized_keys}"
    key_name=$(ssh -i "${TEST_DIR}/key" ${SSH_OPTS} -o BatchMode=yes "${TEST_USER}@localhost" whoami 2>"${TEST_DIR}/key.log")
    test "${key_name}" = "${TEST_USER}"
    CHECK_RESULT $? 0 0 "key login failed: whoami='${key_name}': $(cat "${TEST_DIR}/key.log")"

    # Expected result 8a: authorized_keys returns to the original line count.
    grep -vFf "${TEST_DIR}/key.pub" "${authorized_keys}" >"${TEST_DIR}/restored_keys"
    cp -f "${TEST_DIR}/restored_keys" "${authorized_keys}"
    current_lines=$(wc -l <"${authorized_keys}")
    test "${current_lines}" -eq "${baseline_lines}"
    CHECK_RESULT $? 0 0 "authorized_keys line count is ${current_lines}, baseline ${baseline_lines}"

    # Expected result 8b: the removed temp key can no longer log in.
    ssh -i "${TEST_DIR}/key" ${SSH_OPTS} -o BatchMode=yes -o PreferredAuthentications=publickey \
        "${TEST_USER}@localhost" true >"${TEST_DIR}/key-revoked.log" 2>&1
    revoked_rc=$?
    test "${revoked_rc}" -ne 0 && grep -qi "Permission denied" "${TEST_DIR}/key-revoked.log"
    CHECK_RESULT $? 0 0 "revoked key still logs in: rc=${revoked_rc}: $(cat "${TEST_DIR}/key-revoked.log")"

    # Expected result 8c: temporary key files are deleted.
    rm -f "${TEST_DIR}/key" "${TEST_DIR}/key.pub"
    test ! -e "${TEST_DIR}/key" && test ! -e "${TEST_DIR}/key.pub"
    CHECK_RESULT $? 0 0 "temporary key files still exist"
    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    if [ -n "${USER_HOME:-}" ] && [ -f "${TEST_DIR}/authorized_keys.bak" ]; then
        cp -f "${TEST_DIR}/authorized_keys.bak" "${USER_HOME}/.ssh/authorized_keys"
        chown "${TEST_USER}" "${USER_HOME}/.ssh/authorized_keys"
        rm -f "${USER_HOME}/tc-file.txt"
    fi
    if [ -s "${TEST_DIR}/shadow.bak" ]; then
        usermod -p "$(cut -d: -f2 "${TEST_DIR}/shadow.bak")" "${TEST_USER}"
    fi
    rm -rf "${TEST_DIR}"
    DNF_REMOVE 1
    LOG_INFO "End to restore the test environment."
}

main "$@"
