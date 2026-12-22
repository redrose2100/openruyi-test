#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : container J02: the runtime reports a clear non-zero code for a missing binary
# @TC     : TC-FT-CTR-07

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/container.sh"

EXECUTE_T=300
# 预估实测 <60s；预算余量留给首次 dnf 装包，单例不重启、不改引导。
NAME=ftbatch3_07

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    ctr_prepare
    ctr_image ftbatch3_07 || exit 1
    ctr_container "${NAME}"
    podman rm -f "${NAME}" >/dev/null 2>&1
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    podman run --name "${NAME}" "${CTR_IMAGE}" /bin/absent-binary-07 >/tmp/ft_ctr_07_run.log 2>&1
    run_rc=$?
    inspected=$(podman inspect --format '{{.State.ExitCode}}' "${NAME}" 2>/dev/null)
    failed=no
    case "${run_rc}" in
    126 | 127) [ "${inspected}" = "${run_rc}" ] && failed=yes ;;
    esac
    LOG_INFO "podman_rc=${run_rc} state_exit=${inspected} failed=${failed} err=$(tail -n 2 /tmp/ft_ctr_07_run.log | tr '\n' '|')"

    assert_eq "missing_binary_rc=${failed} run_rc=${run_rc} state_exit=${inspected}" \
        "missing_binary_rc=yes run_rc=${run_rc} state_exit=${inspected}" \
        "a missing entry binary must yield 126/127 consistently in podman and State.ExitCode (J02)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    podman rm -f "${NAME}" >/dev/null 2>&1
    rm -f /tmp/ft_ctr_07_run.log
    ctr_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
