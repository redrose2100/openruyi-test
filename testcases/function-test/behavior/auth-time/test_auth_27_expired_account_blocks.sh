#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : auth-time H05: an account expired with chage -E cannot start a login shell
# @TC     : TC-FT-AUTH-27

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=120

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd chage su date
    tmp_user ft_auth_27_user || exit 1
    yesterday=$(date -d 'yesterday' '+%Y-%m-%d' 2>/dev/null)
    [ -n "${yesterday}" ] || { LOG_ERROR "Precondition failed: date -d yesterday is unsupported"; exit 1; }
    chage -E "${yesterday}" "${TMP_USER}" >/dev/null 2>&1 || {
        LOG_ERROR "Precondition failed: chage -E ${yesterday} ${TMP_USER} failed"
        exit 1
    }
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    su -s /bin/sh -c /bin/true "${TMP_USER}" >/tmp/ft_auth_27_su.log 2>&1
    su_rc=$?
    blocked=no
    [ "${su_rc}" -ne 0 ] && blocked=yes
    LOG_INFO "su_rc=${su_rc} blocked=${blocked} log=$(tail -n 2 /tmp/ft_auth_27_su.log | tr '\n' '|')"

    assert_eq "expired_account_blocked=${blocked}" \
        "expired_account_blocked=yes" \
        "an account expired by chage -E must be refused by the PAM account phase (H05)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -f /tmp/ft_auth_27_su.log
    cleanup_fixture
    LOG_INFO "End to restore the test environment."
}

main "$@"
