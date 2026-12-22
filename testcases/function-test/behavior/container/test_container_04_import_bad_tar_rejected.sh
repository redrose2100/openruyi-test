#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : container J01: podman import rejects a non-tar payload and creates no image
# @TC     : TC-FT-CTR-04

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/container.sh"

EXECUTE_T=300
# 预估实测 <60s；预算余量留给首次 dnf 装包，单例不重启、不改引导。
BAD_TAR=/tmp/ft_ctr_04_bad.tar

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    ctr_prepare
    podman rmi -f localhost/ftbatch3_04:latest >/dev/null 2>&1
    printf 'this is not a tar archive\n' >"${BAD_TAR}" || exit 1
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    podman import "${BAD_TAR}" localhost/ftbatch3_04:latest >/tmp/ft_ctr_04_import.log 2>&1
    import_rc=$?
    listed=$(podman images --format '{{.Repository}}:{{.Tag}}' 2>/dev/null | grep -cxF -- "localhost/ftbatch3_04:latest")
    rejected=no
    [ "${import_rc}" -ne 0 ] && [ "${listed}" -eq 0 ] && rejected=yes
    LOG_INFO "import_rc=${import_rc} listed=${listed} rejected=${rejected} err=$(tail -n 2 /tmp/ft_ctr_04_import.log | tr '\n' '|')"

    assert_eq "bad_import_rejected=${rejected}" \
        "bad_import_rejected=yes" \
        "podman import must fail on a non-tar file and leave no image behind (J01)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    podman rmi -f localhost/ftbatch3_04:latest >/dev/null 2>&1
    rm -f "${BAD_TAR}" /tmp/ft_ctr_04_import.log
    ctr_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
