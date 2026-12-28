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
# 传输层失败标记：用它把"连不上/解析不了"和"认证被拒"分开。文案只作辅证，
# 判定以 rc 为主（见 8c/8b 处的注释）。
TRANSPORT_ERR_RE='connection refused|connection timed out|no route to host|network is unreachable|could not resolve hostname|kex_exchange_identification|connection reset by peer'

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
    if [ "$(id -u)" -ne 0 ]; then
        LOG_WARN "skip: root is required to manage the test user, the shadow entry and sshd"
        exit 255
    fi
    # openruyi 是发版自带用户：缺失属于产品/夹具缺陷，按口径必须判红，不能 exit 255 跳过。
    id -u "${TEST_USER}" >/dev/null 2>&1
    CHECK_RESULT $? 0 0 "user ${TEST_USER} shipped with the image does not exist"
    if ! id -u "${TEST_USER}" >/dev/null 2>&1; then
        LOG_ERROR "user ${TEST_USER} is missing, the ssh credential checks cannot be evaluated"
        exit 1
    fi
    # sshd 由本用例 DNF_INSTALL 装上：起不来/没起来是被测对象缺陷，必须判红。
    systemctl start sshd >/dev/null 2>&1
    sshd_start_rc=$?
    sshd_state=$(systemctl is-active sshd 2>/dev/null)
    test "${sshd_start_rc}" -eq 0 && test "${sshd_state}" = "active"
    CHECK_RESULT $? 0 0 "sshd could not be started: rc=${sshd_start_rc} state='${sshd_state}' log=$(journalctl -u sshd -n 5 --no-pager 2>&1 | tr '\n' '|')"
    if [ "${sshd_state}" != "active" ]; then
        LOG_ERROR "sshd state '${sshd_state}' makes every ssh assertion unevaluable, stop here"
        exit 1
    fi
    grep -E "^${TEST_USER}:" /etc/shadow >"${TEST_DIR}/shadow.bak"
    test -s "${TEST_DIR}/shadow.bak"
    CHECK_RESULT $? 0 0 "/etc/shadow has no entry for ${TEST_USER}, the password restore baseline is missing"
    echo "${TEST_USER}:${TEST_PASS}" | chpasswd
    CHECK_RESULT $? 0 0 "chpasswd failed for ${TEST_USER}"
    USER_HOME=$(getent passwd "${TEST_USER}" | cut -d: -f6)
    test -n "${USER_HOME}" && test -d "${USER_HOME}"
    CHECK_RESULT $? 0 0 "cannot determine an existing home directory for ${TEST_USER} (got '${USER_HOME}')"
    mkdir -p "${USER_HOME}/.ssh"
    touch "${USER_HOME}/.ssh/authorized_keys"
    chown -R "${TEST_USER}" "${USER_HOME}/.ssh"
    cp -f "${USER_HOME}/.ssh/authorized_keys" "${TEST_DIR}/authorized_keys.bak"
    baseline_lines=$(wc -l <"${TEST_DIR}/authorized_keys.bak")
    ssh-keygen -t ed25519 -N '' -f "${TEST_DIR}/key" >/dev/null 2>&1
    keygen_rc=$?
    # 后面 7/8b 都依赖这对密钥真的存在；这里是它们唯一的正对照。
    test "${keygen_rc}" -eq 0 && test -s "${TEST_DIR}/key" && test -s "${TEST_DIR}/key.pub"
    CHECK_RESULT $? 0 0 "ssh-keygen did not produce a key pair: rc=${keygen_rc}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."
    authorized_keys="${USER_HOME}/.ssh/authorized_keys"

    # Expected result 1: an interactive login shows the openruyi prompt.
    # 转录里的输入回显会原样带上脚本喂进去的命令行，所以判据要的信号一律在远端用
    # 变量拼出来（SENTINEL:/DELSETED_OK），这样回显行（含 ${M} 字面量）不会命中。
    sshpass -p "${TEST_PASS}" ssh -tt ${SSH_OPTS} "${TEST_USER}@localhost" >"${TEST_DIR}/session.log" 2>&1 <<'EOF'
whoami
pwd
echo "flags=$-"
tty
M=SE
echo "tc-file-data" > tc-file.txt
echo "${M}NTINEL:$(cat tc-file.txt)"
rm -f tc-file.txt
test ! -e tc-file.txt && echo "DEL${M}ETED_OK"
exit
EOF
    session_rc=$?
    clean_pty_output "${TEST_DIR}/session.log" | tr -d '\r' >"${TEST_DIR}/session.clean"
    grep -q "\[${TEST_USER}@" "${TEST_DIR}/session.clean"
    CHECK_RESULT $? 0 0 "interactive prompt missing, rc=${session_rc}: $(tail -n 10 "${TEST_DIR}/session.clean")"

    # Expected result 2a: whoami prints openruyi.
    grep -qx "${TEST_USER}" "${TEST_DIR}/session.clean"
    CHECK_RESULT $? 0 0 "whoami output mismatch: $(grep -v '^$' "${TEST_DIR}/session.clean" | head -n 5)"

    # Expected result 2b: pwd prints the login user's home directory.
    grep -qx "${USER_HOME}" "${TEST_DIR}/session.clean"
    CHECK_RESULT $? 0 0 "pwd output mismatch: expected '${USER_HOME}', got $(grep -E '^/' "${TEST_DIR}/session.clean" | head -n 3)"

    # Expected result 2c: shell flags contain the interactive marker i.
    grep -qE '^flags=.*i.*$' "${TEST_DIR}/session.clean"
    CHECK_RESULT $? 0 0 "interactive flag is missing: $(grep '^flags=' "${TEST_DIR}/session.clean")"

    # Expected result 2d: tty reports a pseudo terminal.
    grep -qE '^/dev/pts/[0-9]+$' "${TEST_DIR}/session.clean"
    CHECK_RESULT $? 0 0 "tty output is not a pseudo terminal: $(grep -E 'pts|not a tty' "${TEST_DIR}/session.clean")"

    # Expected result 3: the file was written (content echoed back), read and removed with no residue.
    residue=$(sshpass -p "${TEST_PASS}" ssh ${SSH_OPTS} "${TEST_USER}@localhost" \
        'test ! -e tc-file.txt && echo NO_RESIDUE' 2>/dev/null)
    # 远端用 M=SE 拼出 "DEL<M>ETED_OK"，回显行里带的是字面量 ${M} 而非展开值，
    # 所以这里按形态匹配（DEL + 两位 + ETED_OK），避免与拼写逐字耦合。
    grep -q "SENTINEL:tc-file-data" "${TEST_DIR}/session.clean" &&
        grep -qE '^DEL[A-Z]{2}ETED_OK$' "${TEST_DIR}/session.clean" && test "${residue}" = "NO_RESIDUE"
    CHECK_RESULT $? 0 0 "file operation mismatch: residue='${residue}': $(tail -n 8 "${TEST_DIR}/session.clean")"

    # Expected result 4: the session ended cleanly (exit closes the pty, so rc must be 0).
    LOG_INFO "session rc=${session_rc}; logout line: $(grep -i 'logout' "${TEST_DIR}/session.clean" | tr '\n' '|')"
    test "${session_rc}" -eq 0
    CHECK_RESULT $? 0 0 "session did not exit cleanly, rc=${session_rc}: $(tail -n 5 "${TEST_DIR}/session.clean")"

    # Expected result 5: a second connection succeeds and runs commands (positive control for 6/8b).
    reconnect=$(sshpass -p "${TEST_PASS}" ssh ${SSH_OPTS} "${TEST_USER}@localhost" 'echo RECONNECT_OK' 2>/dev/null)
    test "${reconnect}" = "RECONNECT_OK"
    CHECK_RESULT $? 0 0 "reconnect failed: '${reconnect}'"

    # Expected result 6: a wrong password is rejected by the auth layer.
    # 判定以 rc 为主 + 排除传输层失败（同一路径刚在 5 里证明可用），具体提示文案只进日志。
    sshpass -p "WrongNet@1" ssh ${SSH_OPTS} -o NumberOfPasswordPrompts=1 \
        "${TEST_USER}@localhost" true >"${TEST_DIR}/wrong.log" 2>&1
    wrong_rc=$?
    wrong_transport=$(grep -ciE "${TRANSPORT_ERR_RE}" "${TEST_DIR}/wrong.log")
    test "${wrong_rc}" -ne 0 && test "${wrong_transport}" -eq 0
    CHECK_RESULT $? 0 0 "wrong password was not rejected as an auth failure: rc=${wrong_rc} transport_hits=${wrong_transport}: $(cat "${TEST_DIR}/wrong.log")"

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

    # Expected result 8b: the removed temp key can no longer log in (positive control: step 7).
    ssh -i "${TEST_DIR}/key" ${SSH_OPTS} -o BatchMode=yes -o PreferredAuthentications=publickey \
        "${TEST_USER}@localhost" true >"${TEST_DIR}/key-revoked.log" 2>&1
    revoked_rc=$?
    revoked_transport=$(grep -ciE "${TRANSPORT_ERR_RE}" "${TEST_DIR}/key-revoked.log")
    test "${revoked_rc}" -ne 0 && test "${revoked_transport}" -eq 0
    CHECK_RESULT $? 0 0 "revoked key still logs in: rc=${revoked_rc} transport_hits=${revoked_transport}: $(cat "${TEST_DIR}/key-revoked.log")"

    # Expected result 9: the account password is back to the pre-test hash (restore is judged here,
    # not in post_test: CASE_RESULT already fixed the exit code before post_test runs).
    usermod -p "$(cut -d: -f2 "${TEST_DIR}/shadow.bak")" "${TEST_USER}"
    shadow_restore_rc=$?
    hash_now=$(grep -E "^${TEST_USER}:" /etc/shadow | cut -d: -f2)
    test "${shadow_restore_rc}" -eq 0 && test "${hash_now}" = "$(cut -d: -f2 "${TEST_DIR}/shadow.bak")"
    CHECK_RESULT $? 0 0 "password hash was not restored: rc=${shadow_restore_rc} now='${hash_now}'"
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
