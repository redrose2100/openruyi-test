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
# @Date      :   2026-12-23
# @License   :   Mulan PSL v2
# @Desc      :   Security test: five failed authentications leave real pam_faillock records for the account
# @TC        :   TC-SEC-AP-01
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=240
TEST_DIR="/tmp/security_auth_pam_01_faillock_effective"
TMP_USER="secap01usr"
TMP_PW='SecId-2026-Pw#1'
WRONG_PW='Definitely-Wrong-2026'
FAIL_ATTEMPTS=5

function install_or_fail() {
    local pkg=$1 bin=$2
    if command -v "${bin}" >/dev/null 2>&1; then
        return 0
    fi
    ( DNF_INSTALL "${pkg}" )
    install_rc=$?
    if command -v "${bin}" >/dev/null 2>&1; then
        return 0
    fi
    LOG_ERROR "前置校验失败: ${bin} 缺失且装 ${pkg} 后仍不可用 (DNF_INSTALL rc=${install_rc}, 期望 command -v ${bin} 非空; dnf list --available ${pkg} 原文: $(timeout 90 dnf list --available "${pkg}" 2>&1 | timeout 10 head -n 5 | timeout 10 tr '\n' ' '))"
    exit 1
}

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    if [ "$(timeout 10 id -u)" -ne 0 ]; then
        LOG_ERROR "前置校验失败: 需要 root 创建账号并读 faillock (期望 uid=0, 实测 uid=$(timeout 10 id -u))"
        exit 1
    fi
    install_or_fail shadow faillock
    install_or_fail openssh-clients ssh
    install_or_fail shadow useradd

    # sshd 必须在监听：失败认证要经过 password-auth 的 PAM 栈，
    # 直接在本地跑 su/passwd 拿不到"登录失败"这条路径。
    if ! timeout 20 systemctl is-active sshd >/dev/null 2>&1; then
        timeout 30 systemctl start sshd >/dev/null 2>&1
        timeout 20 systemctl is-active sshd >/dev/null 2>&1
        if [ $? -ne 0 ]; then
            LOG_ERROR "前置校验失败: sshd 未运行 (期望 systemctl is-active sshd 为 active, 实测: $(timeout 20 systemctl is-active sshd 2>&1 | timeout 10 tr '\n' ' '); rpm -q --whatprovides /usr/sbin/sshd: $(timeout 30 rpm -q --whatprovides /usr/sbin/sshd 2>&1 | timeout 10 tr '\n' ' '))"
            exit 1
        fi
    fi

    timeout 30 getent passwd "${TMP_USER}" >/dev/null 2>&1 && timeout 30 userdel -r "${TMP_USER}" >/dev/null 2>&1
    if ! timeout 30 useradd -m -s /bin/bash "${TMP_USER}"; then
        LOG_ERROR "前置校验失败: useradd ${TMP_USER} 失败 (期望 rc=0, 实测非 0)"
        exit 1
    fi
    if ! printf '%s:%s\n' "${TMP_USER}" "${TMP_PW}" | timeout 30 chpasswd; then
        LOG_ERROR "前置校验失败: 无法为 ${TMP_USER} 设置初始口令 (期望 chpasswd rc=0, 实测非 0)"
        exit 1
    fi
    timeout 30 faillock --user "${TMP_USER}" --reset >/dev/null 2>&1

    # SSH_ASKPASS_REQUIRE=force 让 ssh 在没有 tty 时也走 askpass，从而把"错口令"
    # 送到 sshd 的 PAM 认证栈；askpass 只回一条固定错口令。
    printf '%s\n' '#!/usr/bin/bash' "printf '%s\\n' '${WRONG_PW}'" >"${TEST_DIR}/askpass.sh"
    timeout 10 chmod 0700 "${TEST_DIR}/askpass.sh"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    attempt=0
    ssh_failed=0
    while [ "${attempt}" -lt "${FAIL_ATTEMPTS}" ]; do
        attempt=$((attempt + 1))
        timeout 40 env SSH_ASKPASS="${TEST_DIR}/askpass.sh" SSH_ASKPASS_REQUIRE=force \
            ssh -o BatchMode=no -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null \
            -o PreferredAuthentications=password -o PubkeyAuthentication=no \
            -o NumberOfPasswordPrompts=1 -o ConnectTimeout=10 \
            "${TMP_USER}@127.0.0.1" true >"${TEST_DIR}/ssh_${attempt}.out" 2>&1
        attempt_rc=$?
        [ "${attempt_rc}" -ne 0 ] && ssh_failed=$((ssh_failed + 1))
    done

    timeout 30 faillock --user "${TMP_USER}" >"${TEST_DIR}/faillock.out" 2>&1
    faillock_rc=$?
    # faillock 输出表头两行 + 每次失败一行，取第一列是日期或以 V/I 标记的行计数。
    fail_records=$(timeout 10 awk 'NF >= 3 && ($1 ~ /^[0-9]/ || $2 == "V" || $2 == "I") { n++ } END { print n + 0 }' "${TEST_DIR}/faillock.out")
    LOG_INFO "失败登录 ${attempt} 次(其中 ssh 非零退出 ${ssh_failed} 次), faillock --user rc=${faillock_rc} 记录 ${fail_records} 条"
    LOG_INFO "faillock 输出:"$'\n'"$(timeout 10 head -n 20 <"${TEST_DIR}/faillock.out")"

    verdict=0
    [ "${fail_records}" -ge 1 ] || verdict=1
    [ "${ssh_failed}" -eq "${FAIL_ATTEMPTS}" ] || verdict=1

    test "${verdict}" -eq 0
    CHECK_RESULT $? 0 0 "object=pam_faillock 失败记录 expected 连错 ${FAIL_ATTEMPTS} 次后 faillock --user ${TMP_USER} 至少 1 条记录 actual ${fail_records} 条(ssh 非零退出 ${ssh_failed}/${FAIL_ATTEMPTS}, faillock rc=${faillock_rc}) output='$(timeout 10 tr '\n' '|' <"${TEST_DIR}/faillock.out" | head -c 400)'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 30 faillock --user "${TMP_USER}" --reset >/dev/null 2>&1
    timeout 30 getent passwd "${TMP_USER}" >/dev/null 2>&1 && timeout 30 userdel -r "${TMP_USER}" >/dev/null 2>&1
    timeout 30 rm -f /var/run/faillock/"${TMP_USER}" 2>/dev/null
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
