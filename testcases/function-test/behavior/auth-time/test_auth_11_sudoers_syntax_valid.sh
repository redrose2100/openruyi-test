#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : auth-time H03: the shipped sudoers tree passes visudo syntax validation
# @TC     : TC-FT-AUTH-11

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"

EXECUTE_T=120
SUDOERS=/etc/sudoers

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd visudo
    if [ ! -f "${SUDOERS}" ]; then
        LOG_ERROR "Precondition failed: ${SUDOERS} is missing on this distro"
        exit 1
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    visudo -c >/tmp/ft_auth_11_visudo.log 2>&1
    visudo_rc=$?
    LOG_INFO "visudo_rc=${visudo_rc} out=$(tr '\n' '|' </tmp/ft_auth_11_visudo.log)"

    assert_eq "visudo_rc=${visudo_rc}" \
        "visudo_rc=0" \
        "${SUDOERS} and every included drop-in must pass visudo -c syntax check (H03)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -f /tmp/ft_auth_11_visudo.log
    LOG_INFO "End to restore the test environment."
}

main "$@"
