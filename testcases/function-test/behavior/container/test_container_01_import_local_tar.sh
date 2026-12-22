#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : container J01: podman import of a local rootfs tar creates a usable image
# @TC     : TC-FT-CTR-01

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/container.sh"

EXECUTE_T=300
# 预估实测 <60s；预算余量留给首次 dnf 装包，单例不重启、不改引导。

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    ctr_prepare
    ctr_make_tar || exit 1
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    ctr_import ftbatch3_01 "${CTR_TAR}"
    import_rc=$?
    listed=$(podman images --format '{{.Repository}}:{{.Tag}}' 2>/dev/null | grep -cxF -- "localhost/ftbatch3_01:latest")
    LOG_INFO "import_rc=${import_rc} listed=${listed} image='${CTR_IMAGE}'"

    assert_eq "import_rc=${import_rc} listed=${listed}" \
        "import_rc=0 listed=1" \
        "podman import of the local tar must publish localhost/ftbatch3_01:latest (J01)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    ctr_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
