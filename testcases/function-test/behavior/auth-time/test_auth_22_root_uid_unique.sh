#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : auth-time H01: exactly one passwd entry owns uid 0 and it is named root
# @TC     : TC-FT-AUTH-22

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"

EXECUTE_T=120

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd awk
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    root_entries=$(awk -F: '$3==0 {print $1}' /etc/passwd 2>/dev/null)
    root_count=$(printf '%s\n' "${root_entries}" | grep -c '[^[:space:]]')
    LOG_INFO "uid0_entries='$(printf '%s' "${root_entries}" | tr '\n' ' ')' count=${root_count}"

    assert_eq "uid0_count=${root_count} uid0_name='${root_entries}'" \
        "uid0_count=1 uid0_name='root'" \
        "only root may own uid 0; a second uid-0 account is an escalation path (H01)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    LOG_INFO "End to restore the test environment."
}

main "$@"
