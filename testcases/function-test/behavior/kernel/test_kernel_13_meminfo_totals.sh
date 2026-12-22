#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : kernel F02: /proc/meminfo reports a sane MemTotal/MemAvailable pair
# @TC     : TC-FT-KERN-13

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"

EXECUTE_T=120

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    [ -r /proc/meminfo ] || { LOG_ERROR "Precondition failed: /proc/meminfo not readable"; exit 1; }
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    total=$(awk '/^MemTotal:/ {print $2; exit}' /proc/meminfo)
    available=$(awk '/^MemAvailable:/ {print $2; exit}' /proc/meminfo)
    LOG_INFO "MemTotal=${total:-missing} MemAvailable=${available:-missing}"

    sane=no
    if [ -n "${total}" ] && [ -n "${available}" ] &&
        [ "${total}" -gt 0 ] && [ "${available}" -ge 0 ] && [ "${available}" -le "${total}" ]; then
        sane=yes
    fi
    assert_eq "sane=${sane}" \
        "sane=yes" \
        "MemTotal must be positive and MemAvailable must be within [0, MemTotal] (F02): total=${total:-missing} available=${available:-missing}"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    LOG_INFO "End to restore the test environment."
}

main "$@"
