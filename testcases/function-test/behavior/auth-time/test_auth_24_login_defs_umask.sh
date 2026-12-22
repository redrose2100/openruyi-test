#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : auth-time H05: login.defs ships a restrictive default UMASK
# @TC     : TC-FT-AUTH-24

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"

EXECUTE_T=120
LOGIN_DEFS=/etc/login.defs

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd awk
    if [ ! -f "${LOGIN_DEFS}" ]; then
        LOG_ERROR "Precondition failed: ${LOGIN_DEFS} is missing on this distro"
        exit 1
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    umask_value=$(awk '$1=="UMASK" {print $2}' "${LOGIN_DEFS}" 2>/dev/null | head -n 1)
    same=no
    case "${umask_value}" in
    022 | 027 | 077) same=yes ;;
    esac
    LOG_INFO "login_defs_umask='${umask_value}' restrictive=${same}"

    assert_eq "umask='${umask_value}' restrictive=${same}" \
        "umask='${umask_value}' restrictive=yes" \
        "login.defs UMASK must be one of 022/027/077 so new homes are not group/world writable (H05)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    LOG_INFO "End to restore the test environment."
}

main "$@"
