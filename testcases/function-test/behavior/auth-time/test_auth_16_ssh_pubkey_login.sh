#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : auth-time H04: public key authentication over 127.0.0.1 runs a command as the temp user
# @TC     : TC-FT-AUTH-16

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/restore.sh"

EXECUTE_T=240
# 预估实测 <60s；预算余量留给首次 dnf 装包，单例不重启、不改引导。
SSH_USER=ft_auth_16_user
HOME_DIR=/home/${SSH_USER}
KEY=/tmp/ft_auth_16_key

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd ssh ssh-keygen useradd systemctl
    snapshot_service sshd
    id -u "${SSH_USER}" >/dev/null 2>&1 && userdel -rf "${SSH_USER}" >/dev/null 2>&1
    useradd -m -s /bin/sh "${SSH_USER}" || exit 1
    mkdir -p "${HOME_DIR}/.ssh" || exit 1
    rm -f "${KEY}" "${KEY}.pub"
    ssh-keygen -q -t ed25519 -N '' -f "${KEY}" || exit 1
    cp "${KEY}.pub" "${HOME_DIR}/.ssh/authorized_keys" || exit 1
    chown -R "${SSH_USER}:${SSH_USER}" "${HOME_DIR}/.ssh"
    chmod 700 "${HOME_DIR}/.ssh"
    chmod 600 "${HOME_DIR}/.ssh/authorized_keys"
    systemctl start sshd >/dev/null 2>&1
    systemctl is-active --quiet sshd || { LOG_ERROR "Precondition failed: sshd cannot be started"; exit 1; }
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    out=$(ssh -i "${KEY}" -o BatchMode=yes -o StrictHostKeyChecking=no \
        -o UserKnownHostsFile=/dev/null -o ConnectTimeout=10 \
        "${SSH_USER}@127.0.0.1" 'id -un' 2>/tmp/ft_auth_16_ssh.err)
    ssh_rc=$?
    LOG_INFO "ssh_rc=${ssh_rc} out='${out}' err=$(tail -n 2 /tmp/ft_auth_16_ssh.err | tr '\n' '|')"

    assert_eq "ssh_rc=${ssh_rc} user='${out}'" \
        "ssh_rc=0 user='${SSH_USER}'" \
        "pubkey auth on 127.0.0.1 must run the command as ${SSH_USER} (H04)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -f "${KEY}" "${KEY}.pub" /tmp/ft_auth_16_ssh.err
    userdel -rf "${SSH_USER}" >/dev/null 2>&1
    restore_service
    LOG_INFO "End to restore the test environment."
}

main "$@"
