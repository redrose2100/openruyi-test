#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : auth-time H05: a /sbin/nologin account cannot start a login shell through su
# @TC     : TC-FT-AUTH-23

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=120

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd su
    if [ ! -x /sbin/nologin ] && [ ! -x /usr/sbin/nologin ]; then
        LOG_ERROR "Precondition failed: no nologin binary at /sbin/nologin or /usr/sbin/nologin"
        exit 1
    fi
    tmp_user ft_auth_23_user || exit 1
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    su - "${TMP_USER}" -c /bin/true >/tmp/ft_auth_23_su.log 2>&1
    su_rc=$?
    blocked=no
    [ "${su_rc}" -ne 0 ] && blocked=yes
    LOG_INFO "su_rc=${su_rc} blocked=${blocked} log=$(tr '\n' '|' </tmp/ft_auth_23_su.log)"

    assert_eq "nologin_su_blocked=${blocked}" \
        "nologin_su_blocked=yes" \
        "su - must refuse a login shell for a /sbin/nologin account (H05)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -f /tmp/ft_auth_23_su.log
    cleanup_fixture
    LOG_INFO "End to restore the test environment."
}

main "$@"
