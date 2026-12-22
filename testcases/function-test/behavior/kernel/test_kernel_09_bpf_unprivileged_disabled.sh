#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : kernel F01: kernel.unprivileged_bpf_disabled matches the KSPP/distro promised value set
# @TC     : TC-FT-KERN-09

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"

EXECUTE_T=120
KEY=kernel.unprivileged_bpf_disabled
ALLOWED="1 2"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd sysctl
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    value=$(sysctl -n "${KEY}" 2>/dev/null | tr -d "[:space:]")
    allowed=no
    for candidate in ${ALLOWED}; do
        if [ "${value}" = "${candidate}" ]; then
            allowed=yes
            break
        fi
    done
    LOG_INFO "${KEY}=${value} allowed=${ALLOWED} result=${allowed}"

    assert_eq "${allowed}" "yes" \
        "${KEY} must be one of [${ALLOWED}] as promised by KSPP and the distro (F01), actual=${value}"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    LOG_INFO "End to restore the test environment."
}

main "$@"
