#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-23
# @License: Mulan PSL v2
# @Desc   : matrix firewall W2 12: filter OUTPUT replace - replacing rule 1 changes its effect
# @TC     : TC-FT-MX-FW-12

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/netns.sh"
source "${OET_PATH}/testcases/lib/fwmatrix.sh"

EXECUTE_T=180

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    fw_prepare "12" "filter_output"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    fw_case "replace"
    assert_eq "verdict=${FW_VERDICT} target=${FW_TARGET} evidence='${FW_EVIDENCE}'" \
        "verdict=ok" \
        "filter OUTPUT replace: replacing rule 1 changes its effect"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    fw_restore
    LOG_INFO "End to restore the test environment."
}

main "$@"
