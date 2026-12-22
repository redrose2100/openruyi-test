#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : kernel F02: transparent_hugepage/enabled has one valid bracketed mode
# @TC     : TC-FT-KERN-14

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"

EXECUTE_T=120
NODE=/sys/kernel/mm/transparent_hugepage/enabled

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    [ -r "${NODE}" ] || { LOG_ERROR "Precondition failed: ${NODE} not readable"; exit 1; }
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    line=$(cat "${NODE}" 2>/dev/null)
    current=$(printf '%s\n' "${line}" | sed -n 's/.*\[\([a-z]*\)\].*/\1/p')
    valid=no
    case "${current}" in
    always | madvise | never) valid=yes ;;
    esac
    LOG_INFO "thp_line='${line}' current='${current}' valid=${valid}"

    assert_eq "valid=${valid}" \
        "valid=yes" \
        "${NODE} must bracket exactly one of always/madvise/never (F02): line=${line}"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    LOG_INFO "End to restore the test environment."
}

main "$@"
