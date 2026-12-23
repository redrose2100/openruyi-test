#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-23
# @License: Mulan PSL v2
# @Desc   : matrix init W2 21: single enabled service autostart - required units start in declared After order
# @TC     : TC-FT-MX-INIT-21

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/initmatrix.sh"

EXECUTE_T=180

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    init_prepare "21" "single_service"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    init_case "dependency_order"
    assert_eq "verdict=${INIT_VERDICT} path=${INIT_PATH} evidence='${INIT_EVIDENCE}'" \
        "verdict=ok" \
        "single_service dependency_order: required units start in declared After order"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    init_restore
    LOG_INFO "End to restore the test environment."
}

main "$@"
