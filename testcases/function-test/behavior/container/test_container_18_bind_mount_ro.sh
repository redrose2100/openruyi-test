#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : container J04: a read-only bind mount exposes the host file inside the container
# @TC     : TC-FT-CTR-18

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/container.sh"

EXECUTE_T=300
# 预估实测 <60s；预算余量留给首次 dnf 装包，单例不重启、不改引导。
HOST_DIR=/tmp/ft_ctr_18_data
MARKER=ft-container-18-bind

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    ctr_prepare
    ctr_image ftbatch3_18 || exit 1
    rm -rf "${HOST_DIR}"
    mkdir -p "${HOST_DIR}" || exit 1
    printf '%s\n' "${MARKER}" >"${HOST_DIR}/marker.txt" || exit 1
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    out=$(podman run --rm -v "${HOST_DIR}:/data:ro" "${CTR_IMAGE}" /bin/cat /data/marker.txt 2>/tmp/ft_ctr_18_run.err)
    run_rc=$?
    LOG_INFO "run_rc=${run_rc} out='${out}' err=$(tail -n 2 /tmp/ft_ctr_18_run.err | tr '\n' '|')"

    assert_eq "run_rc=${run_rc} out='${out}'" \
        "run_rc=0 out='${MARKER}'" \
        "a :ro bind mount must expose ${HOST_DIR}/marker.txt as /data/marker.txt (J04)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${HOST_DIR}" /tmp/ft_ctr_18_run.err
    ctr_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
