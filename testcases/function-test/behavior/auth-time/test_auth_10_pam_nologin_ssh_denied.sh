#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : auth-time H02: pam_nologin in the sshd stack denies a loopback login while /etc/nologin exists
# @TC     : TC-FT-AUTH-10

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/restore.sh"

EXECUTE_T=300
# 预估实测 <60s；预算余量留给首次 dnf 装包，单例不重启、不改引导。
SSH_USER=ft_auth_10_user
SSH_PASS='Ft-10-Pass!'
SSHD_DROPIN=/etc/ssh/sshd_config.d/99-ft-auth-10.conf
NOLOGIN=/etc/nologin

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
    rm -f "${NOLOGIN}"
    LOG_INFO "End to prepare the test environment."
}

function _ft_auth_10_login() {
    sshpass -p "${SSH_PASS}" ssh -o PreferredAuthentications=password \
        -o PubkeyAuthentication=no -o StrictHostKeyChecking=no \
        -o UserKnownHostsFile=/dev/null -o ConnectTimeout=10 \
        "${SSH_USER}@127.0.0.1" 'id -un' 2>/tmp/ft_auth_10_ssh.err
}

function run_test() {
    LOG_INFO "Start to run test."

    printf 'maintenance in progress\n' >"${NOLOGIN}"
    blocked_out=$(_ft_auth_10_login)
    blocked_rc=$?
    rm -f "${NOLOGIN}"
    allowed_out=$(_ft_auth_10_login)
    allowed_rc=$?
    blocked=no
    allowed=no
    [ "${blocked_rc}" -ne 0 ] && blocked=yes
    [ "${allowed_rc}" -eq 0 ] && [ "${allowed_out}" = "${SSH_USER}" ] && allowed=yes
    LOG_INFO "with_nologin_rc=${blocked_rc} blocked=${blocked} without_nologin_rc=${allowed_rc} allowed=${allowed}"

    assert_eq "blocked_with_nologin=${blocked} allowed_after_removal=${allowed}" \
        "blocked_with_nologin=yes allowed_after_removal=yes" \
        "pam_nologin must deny the SSH login while /etc/nologin exists and allow it again after removal (H02)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -f "${NOLOGIN}" "${SSHD_DROPIN}" /tmp/ft_auth_10_ssh.err
    sshd -t >/dev/null 2>&1 && { systemctl reload sshd >/dev/null 2>&1 || systemctl restart sshd >/dev/null 2>&1; }
    userdel -rf "${SSH_USER}" >/dev/null 2>&1
    restore_service
    LOG_INFO "End to restore the test environment."
}

main "$@"
