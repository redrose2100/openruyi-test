#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : kernel F04: the vDSO is mapped into a user process address space
# @TC     : TC-FT-KERN-25

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"

EXECUTE_T=120

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    [ -r /proc/self/maps ] || { LOG_ERROR "Precondition failed: /proc/self/maps not readable"; exit 1; }
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    count=$(grep -c '\[vdso\]' /proc/self/maps 2>/dev/null)
    mapping=$(grep '\[vdso\]' /proc/self/maps 2>/dev/null | head -n 1)
    LOG_INFO "vdso_mappings=${count} first='${mapping}'"

    present=no
    [ "${count}" -ge 1 ] && present=yes
    assert_eq "present=${present}" \
        "present=yes" \
        "the vDSO must be mapped in /proc/self/maps (F04): mappings=${count}"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    LOG_INFO "End to restore the test environment."
}

main "$@"
