#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : auth-time H02: the auth stack runs pam_faillock so lockout survives a failed login burst
# @TC     : TC-FT-AUTH-08

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"

EXECUTE_T=120
PAM_FILE=/etc/pam.d/system-auth

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd grep
    if [ ! -f "${PAM_FILE}" ]; then
        LOG_ERROR "Precondition failed: ${PAM_FILE} is missing on this distro"
        exit 1
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    lock_line=$(grep -E '^[[:space:]]*auth[[:space:]]+.*pam_faillock\.so' "${PAM_FILE}" 2>/dev/null | head -n 1)
    deny_count=$(grep -cE '^[[:space:]]*auth[[:space:]]+.*pam_faillock\.so.*[[:space:]]deny=' "${PAM_FILE}" 2>/dev/null)
    configured=no
    [ -n "${lock_line}" ] && [ "${deny_count}" -ge 1 ] && configured=yes
    LOG_INFO "faillock_line='${lock_line}' deny_count=${deny_count} configured=${configured}"

    assert_eq "faillock_auth=${configured}" \
        "faillock_auth=yes" \
        "${PAM_FILE} must call pam_faillock with an explicit deny= threshold (H02)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    LOG_INFO "End to restore the test environment."
}

main "$@"
