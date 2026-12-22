#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : auth-time H03: a user covered by one NOPASSWD rule is still denied another command
# @TC     : TC-FT-AUTH-13

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=180
DROPIN=/etc/sudoers.d/90-ft-auth-13

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd visudo sudo su
    tmp_user ft_auth_13_user || exit 1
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

    su -s /bin/sh -c 'sudo -n /bin/false' "${TMP_USER}" >/tmp/ft_auth_13_sudo.log 2>&1
    sudo_rc=$?
    denied=no
    [ "${sudo_rc}" -ne 0 ] && denied=yes
    LOG_INFO "sudo_rc=${sudo_rc} denied=${denied} log=$(tail -n 2 /tmp/ft_auth_13_sudo.log | tr '\n' '|')"

    assert_eq "unlisted_command_denied=${denied}" \
        "unlisted_command_denied=yes" \
        "sudo must deny /bin/false for ${TMP_USER} when only /bin/true is listed (H03)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -f "${DROPIN}" /tmp/ft_auth_13_sudo.log
    cleanup_fixture
    LOG_INFO "End to restore the test environment."
}

main "$@"
