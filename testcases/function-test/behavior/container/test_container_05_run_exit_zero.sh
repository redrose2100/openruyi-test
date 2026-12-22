#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : container J02: a successful command exits 0 and --rm removes the container
# @TC     : TC-FT-CTR-05

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/container.sh"

EXECUTE_T=300
# 预估实测 <60s；预算余量留给首次 dnf 装包，单例不重启、不改引导。
NAME=ftbatch3_05

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    ctr_prepare
    ctr_image ftbatch3_05 || exit 1
    ctr_container "${NAME}"
    podman rm -f "${NAME}" >/dev/null 2>&1
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    podman run --rm --name "${NAME}" "${CTR_IMAGE}" /bin/true >/tmp/ft_ctr_05_run.log 2>&1
    run_rc=$?
    leftover=$(podman ps -a --format '{{.Names}}' 2>/dev/null | grep -cxF -- "${NAME}")
    LOG_INFO "run_rc=${run_rc} leftover=${leftover} err=$(tail -n 2 /tmp/ft_ctr_05_run.log | tr '\n' '|')"

    assert_eq "run_rc=${run_rc} leftover=${leftover}" \
        "run_rc=0 leftover=0" \
        "podman run /bin/true must exit 0 and --rm must leave no container named ${NAME} (J02)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    podman rm -f "${NAME}" >/dev/null 2>&1
    rm -f /tmp/ft_ctr_05_run.log
    ctr_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
