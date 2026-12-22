#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : container J02: podman save/load roundtrip preserves the local image
# @TC     : TC-FT-CTR-03

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/container.sh"

EXECUTE_T=300
# 预估实测 <60s；预算余量留给首次 dnf 装包，单例不重启、不改引导。
ARCHIVE=/tmp/ft_ctr_03.tar

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    ctr_prepare
    ctr_image ftbatch3_03 || exit 1
    rm -f "${ARCHIVE}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    podman save -o "${ARCHIVE}" "${CTR_IMAGE}" >/tmp/ft_ctr_03_save.log 2>&1
    save_rc=$?
    podman rmi -f "${CTR_IMAGE}" >/dev/null 2>&1
    before_load=$(podman images --format '{{.Repository}}:{{.Tag}}' 2>/dev/null | grep -cxF -- "${CTR_IMAGE}")
    podman load -i "${ARCHIVE}" >/tmp/ft_ctr_03_load.log 2>&1
    load_rc=$?
    after_load=$(podman images --format '{{.Repository}}:{{.Tag}}' 2>/dev/null | grep -cxF -- "${CTR_IMAGE}")
    LOG_INFO "save_rc=${save_rc} load_rc=${load_rc} before_load=${before_load} after_load=${after_load} archive=$(stat -c '%s' "${ARCHIVE}" 2>/dev/null)"

    assert_eq "save=${save_rc} load=${load_rc} after_rmi=${before_load} after_load=${after_load}" \
        "save=0 load=0 after_rmi=0 after_load=1" \
        "podman save then load must restore the same local image without a registry (J02)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -f "${ARCHIVE}" /tmp/ft_ctr_03_save.log /tmp/ft_ctr_03_load.log
    ctr_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
