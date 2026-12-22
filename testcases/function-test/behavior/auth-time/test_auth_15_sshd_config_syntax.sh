#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : auth-time H04: the shipped sshd_config passes sshd -t before any reload
# @TC     : TC-FT-AUTH-15

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"

EXECUTE_T=120
SSHD_CONFIG=/etc/ssh/sshd_config

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd sshd
    if [ ! -f "${SSHD_CONFIG}" ]; then
        LOG_ERROR "Precondition failed: ${SSHD_CONFIG} is missing on this distro"
        exit 1
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    sshd -t >/tmp/ft_auth_15_sshd_t.log 2>&1
    sshd_rc=$?
    LOG_INFO "sshd_t_rc=${sshd_rc} out=$(tr '\n' '|' </tmp/ft_auth_15_sshd_t.log)"

    assert_eq "sshd_t_rc=${sshd_rc}" \
        "sshd_t_rc=0" \
        "sshd -t must accept ${SSHD_CONFIG} and its drop-ins (H04)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -f /tmp/ft_auth_15_sshd_t.log
    LOG_INFO "End to restore the test environment."
}

main "$@"
