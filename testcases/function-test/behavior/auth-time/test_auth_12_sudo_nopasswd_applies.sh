#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : auth-time H03: a dropped-in NOPASSWD rule lets the temp user run the allowed command
# @TC     : TC-FT-AUTH-12

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=180
DROPIN=/etc/sudoers.d/90-ft-auth-12

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd visudo sudo su
    tmp_user ft_auth_12_user || exit 1
    rm -f "${DROPIN}"
    printf '%s ALL=(root) NOPASSWD: /bin/true\n' "${TMP_USER}" >"${DROPIN}"
    chmod 0440 "${DROPIN}"
    visudo -c >/dev/null 2>&1 || {
        LOG_ERROR "Precondition failed: the test drop-in ${DROPIN} does not pass visudo -c"
        exit 1
    }
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    su -s /bin/sh -c 'sudo -n /bin/true' "${TMP_USER}" >/tmp/ft_auth_12_sudo.log 2>&1
    sudo_rc=$?
    allowed=no
    [ "${sudo_rc}" -eq 0 ] && allowed=yes
    LOG_INFO "sudo_rc=${sudo_rc} allowed=${allowed} log=$(tail -n 2 /tmp/ft_auth_12_sudo.log | tr '\n' '|')"

    assert_eq "nopasswd_sudo=${allowed}" \
        "nopasswd_sudo=yes" \
        "the NOPASSWD drop-in must allow ${TMP_USER} to run /bin/true without a password (H03)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -f "${DROPIN}" /tmp/ft_auth_12_sudo.log
    cleanup_fixture
    LOG_INFO "End to restore the test environment."
}

main "$@"
