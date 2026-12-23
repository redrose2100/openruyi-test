#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-23
# @License: Mulan PSL v2
# @Desc   : matrix container-matrix W2 01: overlayfs graph driver - a local imported image is listed and runnable
# @TC     : TC-FT-MX-CTR-01

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/container.sh"
source "${OET_PATH}/testcases/lib/containermatrix.sh"

EXECUTE_T=180

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    cm_prepare "01" "overlayfs"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    cm_case "image_present"
    assert_eq "verdict=${CM_VERDICT} driver=${CM_DRIVER} evidence='${CM_EVIDENCE}'" \
        "verdict=ok" \
        "overlayfs image_present: a local imported image is listed and runnable"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    cm_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
