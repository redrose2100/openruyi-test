#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : install-upgrade K01: /etc/os-release is delivered by an installed package
# @TC     : TC-FT-UPG-01

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"

EXECUTE_T=120

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd rpm
    if [ ! -f /etc/os-release ]; then
        LOG_ERROR "Precondition failed: /etc/os-release is missing; no install path identity is shipped"
        exit 1
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    owner=$(rpm -qf /etc/os-release 2>/dev/null)
    owner_rc=$?
    identity=$(awk -F= '$1=="ID" {gsub(/"/, "", $2); print $2}' /etc/os-release 2>/dev/null)
    LOG_INFO "rpm_qf_rc=${owner_rc} owner='${owner}' id='${identity}'"

    assert_eq "owner_rc=${owner_rc} owner='${owner}'" \
        "owner_rc=0 owner='${owner}'" \
        "/etc/os-release must be owned by a shipped package, not hand-written (K01)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    LOG_INFO "End to restore the test environment."
}

main "$@"
