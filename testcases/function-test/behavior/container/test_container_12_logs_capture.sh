#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : container J02: stdout written by the container is retrievable through podman logs
# @TC     : TC-FT-CTR-12

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/container.sh"

EXECUTE_T=300
# 预估实测 <60s；预算余量留给首次 dnf 装包，单例不重启、不改引导。
NAME=ftbatch3_12
MARKER=ft-container-12-marker

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    ctr_prepare
    ctr_image ftbatch3_12 || exit 1
    ctr_container "${NAME}"
    podman rm -f "${NAME}" >/dev/null 2>&1
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    podman run --name "${NAME}" "${CTR_IMAGE}" /bin/echo "${MARKER}" >/dev/null 2>&1
    run_rc=$?
    found=$(podman logs "${NAME}" 2>/dev/null | grep -cxF -- "${MARKER}")
    logs=$(podman logs "${NAME}" 2>/dev/null | tr '\n' '|')
    LOG_INFO "run_rc=${run_rc} found=${found} logs='${logs}'"

    assert_eq "run_rc=${run_rc} marker_lines=${found}" \
        "run_rc=0 marker_lines=1" \
        "podman logs must return the line echoed by the container (J02)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    podman rm -f -t 0 "${NAME}" >/dev/null 2>&1
    ctr_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
