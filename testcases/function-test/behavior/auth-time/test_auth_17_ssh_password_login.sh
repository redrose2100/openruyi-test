#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : auth-time H04: password authentication over 127.0.0.1 succeeds for a valid password
# @TC     : TC-FT-AUTH-17

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/restore.sh"

EXECUTE_T=300
# 预估实测 <60s；预算余量留给首次 dnf 装包，单例不重启、不改引导。
SSH_USER=ft_auth_17_user
SSH_PASS='Ft-17-Pass!'
SSHD_DROPIN=/etc/ssh/sshd_config.d/99-ft-auth-17.conf

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    command -v sshpass >/dev/null 2>&1 || DNF_INSTALL sshpass
    require_cmd ssh sshpass systemctl
    snapshot_service sshd
    id -u "${SSH_USER}" >/dev/null 2>&1 && userdel -rf "${SSH_USER}" >/dev/null 2>&1
    useradd -m -s /bin/sh "${SSH_USER}" || exit 1
    printf '%s:%s\n' "${SSH_USER}" "${SSH_PASS}" | chpasswd || exit 1
    mkdir -p /etc/ssh/sshd_config.d
    printf 'PasswordAuthentication yes\n' >"${SSHD_DROPIN}"
    sshd -t >/dev/null 2>&1 || {
        LOG_ERROR "Precondition failed: sshd -t rejects ${SSHD_DROPIN}"
        exit 1
    }
    systemctl reload sshd >/dev/null 2>&1 || systemctl restart sshd >/dev/null 2>&1
    systemctl is-active --quiet sshd || { LOG_ERROR "Precondition failed: sshd is not active"; exit 1; }
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    out=$(sshpass -p "${SSH_PASS}" ssh -o PreferredAuthentications=password \
        -o PubkeyAuthentication=no -o StrictHostKeyChecking=no \
        -o UserKnownHostsFile=/dev/null -o ConnectTimeout=10 \
        "${SSH_USER}@127.0.0.1" 'id -un' 2>/tmp/ft_auth_17_ssh.err)
    ssh_rc=$?
    LOG_INFO "ssh_rc=${ssh_rc} out='${out}' err=$(tail -n 2 /tmp/ft_auth_17_ssh.err | tr '\n' '|')"

    assert_eq "ssh_rc=${ssh_rc} user='${out}'" \
        "ssh_rc=0 user='${SSH_USER}'" \
        "password auth on 127.0.0.1 must run the command as ${SSH_USER} (H04)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -f "${SSHD_DROPIN}" /tmp/ft_auth_17_ssh.err
    sshd -t >/dev/null 2>&1 && { systemctl reload sshd >/dev/null 2>&1 || systemctl restart sshd >/dev/null 2>&1; }
    userdel -rf "${SSH_USER}" >/dev/null 2>&1
    restore_service
    LOG_INFO "End to restore the test environment."
}

main "$@"
