#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : auth-time H04: a wrong password is rejected over 127.0.0.1
# @TC     : TC-FT-AUTH-18

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/restore.sh"

EXECUTE_T=300
# 预估实测 <60s；预算余量留给首次 dnf 装包，单例不重启、不改引导。
SSH_USER=ft_auth_18_user
SSH_PASS='Ft-18-Pass!'
SSHD_DROPIN=/etc/ssh/sshd_config.d/99-ft-auth-18.conf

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

    sshpass -p 'Definitely-Wrong-18' ssh -o PreferredAuthentications=password \
        -o PubkeyAuthentication=no -o StrictHostKeyChecking=no \
        -o UserKnownHostsFile=/dev/null -o ConnectTimeout=10 \
        "${SSH_USER}@127.0.0.1" 'id -un' >/tmp/ft_auth_18_ssh.log 2>&1
    ssh_rc=$?
    rejected=no
    [ "${ssh_rc}" -ne 0 ] && rejected=yes
    LOG_INFO "ssh_rc=${ssh_rc} rejected=${rejected} err=$(tail -n 2 /tmp/ft_auth_18_ssh.log | tr '\n' '|')"

    assert_eq "wrong_password_rejected=${rejected}" \
        "wrong_password_rejected=yes" \
        "sshd must reject a wrong password for ${SSH_USER} over 127.0.0.1 (H04): rc=${ssh_rc}"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -f "${SSHD_DROPIN}" /tmp/ft_auth_18_ssh.log
    sshd -t >/dev/null 2>&1 && { systemctl reload sshd >/dev/null 2>&1 || systemctl restart sshd >/dev/null 2>&1; }
    userdel -rf "${SSH_USER}" >/dev/null 2>&1
    restore_service
    LOG_INFO "End to restore the test environment."
}

main "$@"
