#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : container J03: -p creates a host port mapping that podman port reports
# @TC     : TC-FT-CTR-17

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/container.sh"

EXECUTE_T=300
# 预估实测 <60s；预算余量留给首次 dnf 装包，单例不重启、不改引导。
NAME=ftbatch3_17
CONTAINER_PORT=18081

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    ctr_prepare
    ctr_image ftbatch3_17 || exit 1
    ctr_container "${NAME}"
    podman rm -f "${NAME}" >/dev/null 2>&1
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    podman run -d --name "${NAME}" -p "127.0.0.1::${CONTAINER_PORT}" \
        "${CTR_IMAGE}" /bin/sleep 120 >/tmp/ft_ctr_17_run.log 2>&1
    run_rc=$?
    mapping=$(podman port "${NAME}" "${CONTAINER_PORT}/tcp" 2>/dev/null | head -n 1)
    host_port=${mapping##*:}
    mapped=no
    case "${mapping}" in
    *"->${CONTAINER_PORT}/tcp") [ -n "${host_port}" ] && [ "${host_port}" != "${mapping}" ] && mapped=yes ;;
    esac
    LOG_INFO "run_rc=${run_rc} mapping='${mapping}' host_port='${host_port}' mapped=${mapped}"

    assert_eq "run_rc=${run_rc} mapped=${mapped} mapping='${mapping}'" \
        "run_rc=0 mapped=yes mapping='${mapping}'" \
        "-p 127.0.0.1::${CONTAINER_PORT} must publish a host port bound to loopback (J03)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    podman rm -f -t 0 "${NAME}" >/dev/null 2>&1
    rm -f /tmp/ft_ctr_17_run.log
    ctr_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
