#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : auth-time H01: passwd -l / -u toggles the leading lock marker in /etc/shadow
# @TC     : TC-FT-AUTH-03

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=120

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd useradd passwd chpasswd awk
    tmp_user ft_auth_03_user || exit 1
    printf '%s:%s\n' "${TMP_USER}" 'Ft-03-Pass!' | chpasswd || exit 1
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    passwd -l "${TMP_USER}" >/dev/null 2>&1
    lock_rc=$?
    locked_hash=$(awk -F: -v u="${TMP_USER}" '$1==u {print $2}' /etc/shadow 2>/dev/null)
    passwd -u "${TMP_USER}" >/dev/null 2>&1
    unlock_rc=$?
    unlocked_hash=$(awk -F: -v u="${TMP_USER}" '$1==u {print $2}' /etc/shadow 2>/dev/null)
    locked=no
    unlocked=no
    case "${locked_hash}" in '!'*) locked=yes ;; esac
    case "${unlocked_hash}" in '!'*) ;; *) unlocked=yes ;; esac
    LOG_INFO "lock_rc=${lock_rc} unlock_rc=${unlock_rc} locked_marker=${locked} unlocked_marker=${unlocked}"

    assert_eq "lock=${lock_rc} unlock=${unlock_rc} locked=${locked} unlocked=${unlocked}" \
        "lock=0 unlock=0 locked=yes unlocked=yes" \
        "passwd -l must prefix the shadow hash with '!' and passwd -u must remove it (H01)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    cleanup_fixture
    LOG_INFO "End to restore the test environment."
}

main "$@"
