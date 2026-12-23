#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-23
# @License: Mulan PSL v2
# @Desc   : matrix container-matrix W2 08: vfs graph driver - writable layer accounting works and --read-only rejects writes
# @TC     : TC-FT-MX-CTR-08

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/container.sh"
source "${OET_PATH}/testcases/lib/containermatrix.sh"

EXECUTE_T=180

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    cm_prepare "08" "vfs"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    cm_case "writable_layer"
    assert_eq "verdict=${CM_VERDICT} driver=${CM_DRIVER} evidence='${CM_EVIDENCE}'" \
        "verdict=ok" \
        "vfs writable_layer: writable layer accounting works and --read-only rejects writes"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    cm_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
