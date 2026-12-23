#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-23
# @License: Mulan PSL v2
# @Desc   : matrix container-matrix W2 17: fuse-overlayfs mount program - container exit codes 0 and 1 are propagated verbatim
# @TC     : TC-FT-MX-CTR-17

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/container.sh"
source "${OET_PATH}/testcases/lib/containermatrix.sh"

EXECUTE_T=180

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    cm_prepare "17" "fuse_overlayfs"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    cm_case "run_exit_code"
    assert_eq "verdict=${CM_VERDICT} driver=${CM_DRIVER} evidence='${CM_EVIDENCE}'" \
        "verdict=ok" \
        "fuse_overlayfs run_exit_code: container exit codes 0 and 1 are propagated verbatim"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    cm_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
