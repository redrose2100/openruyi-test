#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : kernel F02: /proc/cpuinfo processor entries match the online CPU count
# @TC     : TC-FT-KERN-12

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"

EXECUTE_T=120

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd nproc
    [ -r /proc/cpuinfo ] || { LOG_ERROR "Precondition failed: /proc/cpuinfo not readable"; exit 1; }
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    processors=$(grep -c '^processor[[:space:]]*:' /proc/cpuinfo)
    online=$(nproc)
    LOG_INFO "cpuinfo_processors=${processors} online=${online}"

    consistent=no
    if [ "${processors}" -gt 0 ] && [ "${processors}" -eq "${online}" ]; then
        consistent=yes
    fi
    assert_eq "consistent=${consistent}" \
        "consistent=yes" \
        "/proc/cpuinfo processor entries must equal the online CPU count (F02): processors=${processors} online=${online}"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    LOG_INFO "End to restore the test environment."
}

main "$@"
