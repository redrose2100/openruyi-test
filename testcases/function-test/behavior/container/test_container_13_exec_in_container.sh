#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : container J02: podman exec runs a command inside a running container
# @TC     : TC-FT-CTR-13

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/container.sh"

EXECUTE_T=300
# 预估实测 <60s；预算余量留给首次 dnf 装包，单例不重启、不改引导。
NAME=ftbatch3_13

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    ctr_prepare
    ctr_image ftbatch3_13 || exit 1
    ctr_container "${NAME}"
    podman rm -f "${NAME}" >/dev/null 2>&1
    podman run -d --name "${NAME}" "${CTR_IMAGE}" /bin/sleep 120 >/dev/null 2>&1 || exit 1
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    podman exec "${NAME}" /bin/true >/tmp/ft_ctr_13_exec.log 2>&1
    exec_rc=$?
    status=$(podman inspect --format '{{.State.Status}}' "${NAME}" 2>/dev/null)
    LOG_INFO "exec_rc=${exec_rc} status='${status}' err=$(tail -n 2 /tmp/ft_ctr_13_exec.log | tr '\n' '|')"

    assert_eq "exec_rc=${exec_rc} container_status='${status}'" \
        "exec_rc=0 container_status='running'" \
        "podman exec must run /bin/true inside the running container without stopping it (J02)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    podman rm -f -t 0 "${NAME}" >/dev/null 2>&1
    rm -f /tmp/ft_ctr_13_exec.log
    ctr_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
