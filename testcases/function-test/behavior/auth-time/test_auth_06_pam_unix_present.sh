#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : auth-time H02: the system-auth stack binds pam_unix for auth and password
# @TC     : TC-FT-AUTH-06

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"

EXECUTE_T=120
PAM_FILE=/etc/pam.d/system-auth

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd grep
    # 栈文件属于产品交付内容，缺失按产品缺陷判红，不走 skip。
    if [ ! -f "${PAM_FILE}" ]; then
        LOG_ERROR "Precondition failed: ${PAM_FILE} is missing on this distro"
        exit 1
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    auth_line=$(grep -E '^[[:space:]]*auth[[:space:]]+.*pam_unix\.so' "${PAM_FILE}" 2>/dev/null | head -n 1)
    pass_line=$(grep -E '^[[:space:]]*password[[:space:]]+.*pam_unix\.so' "${PAM_FILE}" 2>/dev/null | head -n 1)
    bound=no
    [ -n "${auth_line}" ] && [ -n "${pass_line}" ] && bound=yes
    LOG_INFO "auth_line='${auth_line}' password_line='${pass_line}' bound=${bound}"

    assert_eq "pam_unix_bound=${bound}" \
        "pam_unix_bound=yes" \
        "${PAM_FILE} must run pam_unix for both auth and password (H02)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    LOG_INFO "End to restore the test environment."
}

main "$@"
