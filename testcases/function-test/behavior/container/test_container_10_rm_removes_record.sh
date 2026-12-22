#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : container J02: podman rm removes the container record from ps -a
# @TC     : TC-FT-CTR-10

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/container.sh"

EXECUTE_T=300
# 预估实测 <60s；预算余量留给首次 dnf 装包，单例不重启、不改引导。
NAME=ftbatch3_10

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    ctr_prepare
    ctr_image ftbatch3_10 || exit 1
    ctr_container "${NAME}"
    podman rm -f "${NAME}" >/dev/null 2>&1
    podman run -d --name "${NAME}" "${CTR_IMAGE}" /bin/sleep 60 >/dev/null 2>&1 || exit 1
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    podman rm -f -t 2 "${NAME}" >/tmp/ft_ctr_10_rm.log 2>&1
    rm_rc=$?
    left=$(podman ps -a --format '{{.Names}}' 2>/dev/null | grep -cxF -- "${NAME}")
    LOG_INFO "rm_rc=${rm_rc} left=${left}"

    assert_eq "rm_rc=${rm_rc} left=${left}" \
        "rm_rc=0 left=0" \
        "podman rm -f must remove ${NAME} so podman ps -a no longer lists it (J02)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    podman rm -f -t 0 "${NAME}" >/dev/null 2>&1
    rm -f /tmp/ft_ctr_10_rm.log
    ctr_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
