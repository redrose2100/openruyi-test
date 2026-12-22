#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : kernel F05: machine check exposes at least one bank control node
# @TC     : TC-FT-KERN-29

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=120
MCDIR=/sys/devices/system/machinecheck/machinecheck0

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    if [ ! -d "${MCDIR}" ]; then
        fixture_skip no_machinecheck "no ${MCDIR} on this platform"
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    banks=$(find "${MCDIR}" -maxdepth 1 -name 'bank[0-9]*' 2>/dev/null | wc -l)
    sample=$(find "${MCDIR}" -maxdepth 1 -name 'bank[0-9]*' 2>/dev/null | sort | head -n 1)
    LOG_INFO "machinecheck_banks=${banks} sample='${sample}'"

    present=no
    [ "${banks}" -ge 1 ] && present=yes
    assert_eq "banks_present=${present}" \
        "banks_present=yes" \
        "machinecheck0 must expose at least one bank control node (F05): banks=${banks}"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    LOG_INFO "End to restore the test environment."
}

main "$@"
