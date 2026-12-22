#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : kernel F04: userland time conversion handles an epoch beyond 2^32 correctly
# @TC     : TC-FT-KERN-26

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"

EXECUTE_T=120

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd date
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    year=$(date -u -d @4294967296 +%Y 2>/dev/null)
    rc=$?
    LOG_INFO "date_rc=${rc} year='${year}'"

    assert_eq "year=${year}" \
        "year=2106" \
        "epoch 4294967296 (2^32) must convert to 2106, proving 64-bit time_t handling (F04)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    LOG_INFO "End to restore the test environment."
}

main "$@"
