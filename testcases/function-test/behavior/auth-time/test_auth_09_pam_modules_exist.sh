#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : auth-time H02: every pam_*.so referenced by system-auth exists on disk
# @TC     : TC-FT-AUTH-09

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"

EXECUTE_T=120
PAM_FILE=/etc/pam.d/system-auth
PAM_DIR=/usr/lib64/security

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd grep awk
    if [ ! -f "${PAM_FILE}" ]; then
        LOG_ERROR "Precondition failed: ${PAM_FILE} is missing on this distro"
        exit 1
    fi
    [ -d "${PAM_DIR}" ] || PAM_DIR=/lib64/security
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    modules=$(grep -oE 'pam_[a-z0-9_]+\.so' "${PAM_FILE}" 2>/dev/null | sort -u)
    total=0
    missing=""
    for module in ${modules}; do
        total=$((total + 1))
        if [ ! -f "${PAM_DIR}/${module}" ]; then
            missing="${missing} ${module}"
        fi
    done
    LOG_INFO "pam_dir=${PAM_DIR} modules=${total} missing='${missing}'"

    assert_eq "missing_modules='${missing}'" \
        "missing_modules=''" \
        "all modules referenced by ${PAM_FILE} must exist under ${PAM_DIR} (H02)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    LOG_INFO "End to restore the test environment."
}

main "$@"
