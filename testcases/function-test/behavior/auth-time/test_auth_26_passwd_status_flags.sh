#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : auth-time H05: passwd -S reports P for a set password and L after locking
# @TC     : TC-FT-AUTH-26

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=120

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd useradd passwd chpasswd
    tmp_user ft_auth_26_user || exit 1
    printf '%s:%s\n' "${TMP_USER}" 'Ft-26-Pass!' | chpasswd || exit 1
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    status_set=$(passwd -S "${TMP_USER}" 2>/dev/null | awk '{print $2}')
    passwd -l "${TMP_USER}" >/dev/null 2>&1
    status_locked=$(passwd -S "${TMP_USER}" 2>/dev/null | awk '{print $2}')
    LOG_INFO "status_after_set='${status_set}' status_after_lock='${status_locked}'"

    assert_eq "after_set='${status_set}' after_lock='${status_locked}'" \
        "after_set='P' after_lock='L'" \
        "passwd -S must move from P (usable password) to L (locked) after passwd -l (H05)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    cleanup_fixture
    LOG_INFO "End to restore the test environment."
}

main "$@"
