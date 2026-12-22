#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : kernel F02: /proc/sys/kernel osrelease agrees with uname -r
# @TC     : TC-FT-KERN-11

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"

EXECUTE_T=120

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd uname
    [ -r /proc/sys/kernel/ostype ] && [ -r /proc/sys/kernel/osrelease ] || {
        LOG_ERROR "Precondition failed: /proc/sys/kernel/{ostype,osrelease} not readable"
        exit 1
    }
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    ostype=$(tr -d '[:space:]' </proc/sys/kernel/ostype)
    osrelease=$(tr -d '[:space:]' </proc/sys/kernel/osrelease)
    uname_r=$(uname -r)
    LOG_INFO "ostype='${ostype}' osrelease='${osrelease}' uname_r='${uname_r}'"

    consistent=no
    [ "${ostype}" = "Linux" ] && [ "${osrelease}" = "${uname_r}" ] && consistent=yes
    assert_eq "consistent=${consistent}" \
        "consistent=yes" \
        "/proc/sys/kernel/ostype must be Linux and osrelease must equal uname -r (F02): ostype=${ostype} osrelease=${osrelease}"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    LOG_INFO "End to restore the test environment."
}

main "$@"
