#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : kernel F04: the base shell is a 64-bit ELF object
# @TC     : TC-FT-KERN-24

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"

EXECUTE_T=180

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    command -v readelf >/dev/null 2>&1 || DNF_INSTALL binutils
    require_cmd readelf
    [ -e /bin/sh ] || { LOG_ERROR "Precondition failed: /bin/sh is missing"; exit 1; }
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    class=$(readelf -h /bin/sh 2>/dev/null | awk -F: '/Class:/ {gsub(/^[ \t]+/, "", $2); print $2; exit}')
    LOG_INFO "readelf Class='${class}'"

    assert_eq "${class}" "ELF64" "/bin/sh must be an ELF64 object on the 64-bit ABI (F04)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    LOG_INFO "End to restore the test environment."
}

main "$@"
