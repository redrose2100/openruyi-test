#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : kernel F04: uname -m and getconf LONG_BIT agree on the ABI width
# @TC     : TC-FT-KERN-23

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=120

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd uname getconf
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    arch=$(uname -m)
    bits=$(getconf LONG_BIT)
    case "${arch}" in
    x86_64 | aarch64 | ppc64le | s390x | riscv64) expect=64 ;;
    i386 | i486 | i586 | i686 | armv7l) expect=32 ;;
    *) expect="" ;;
    esac
    if [ -z "${expect}" ]; then
        fixture_skip unsupported_arch "uname -m=${arch} is outside the ABI matrix"
    fi
    LOG_INFO "arch=${arch} LONG_BIT=${bits} expected=${expect}"

    assert_eq "bits=${bits}" \
        "bits=${expect}" \
        "getconf LONG_BIT must match uname -m ${arch} (F04)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    LOG_INFO "End to restore the test environment."
}

main "$@"
