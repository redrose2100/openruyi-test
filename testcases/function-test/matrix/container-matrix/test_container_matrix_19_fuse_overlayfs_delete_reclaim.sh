#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-23
# @License: Mulan PSL v2
# @Desc   : matrix container-matrix W2 19: fuse-overlayfs mount program - removing the container reclaims its writable layer
# @TC     : TC-FT-MX-CTR-19

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/container.sh"
source "${OET_PATH}/testcases/lib/containermatrix.sh"

EXECUTE_T=180

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    cm_prepare "19" "fuse_overlayfs"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    cm_case "delete_reclaim"
    assert_eq "verdict=${CM_VERDICT} driver=${CM_DRIVER} evidence='${CM_EVIDENCE}'" \
        "verdict=ok" \
        "fuse_overlayfs delete_reclaim: removing the container reclaims its writable layer"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    cm_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
