#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : container J02: podman stop ends a running container with state exited
# @TC     : TC-FT-CTR-09

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/container.sh"

EXECUTE_T=300
# 预估实测 <60s；预算余量留给首次 dnf 装包，单例不重启、不改引导。
NAME=ftbatch3_09

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    ctr_prepare
    ctr_image ftbatch3_09 || exit 1
    ctr_container "${NAME}"
    podman rm -f "${NAME}" >/dev/null 2>&1
    podman run -d --name "${NAME}" "${CTR_IMAGE}" /bin/sleep 120 >/dev/null 2>&1 || exit 1
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    podman stop -t 2 "${NAME}" >/tmp/ft_ctr_09_stop.log 2>&1
    stop_rc=$?
    status=$(podman inspect --format '{{.State.Status}}' "${NAME}" 2>/dev/null)
    running=$(podman ps --format '{{.Names}}' 2>/dev/null | grep -cxF -- "${NAME}")
    LOG_INFO "stop_rc=${stop_rc} status='${status}' still_running=${running}"

    assert_eq "stop_rc=${stop_rc} status='${status}' running=${running}" \
        "stop_rc=0 status='exited' running=0" \
        "podman stop must move ${NAME} from running to exited within the grace period (J02)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    podman rm -f -t 0 "${NAME}" >/dev/null 2>&1
    rm -f /tmp/ft_ctr_09_stop.log
    ctr_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
