#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : container J02: podman restart keeps the container id and returns it to running
# @TC     : TC-FT-CTR-11

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/container.sh"

EXECUTE_T=300
# 预估实测 <60s；预算余量留给首次 dnf 装包，单例不重启、不改引导。
NAME=ftbatch3_11

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    ctr_prepare
    ctr_image ftbatch3_11 || exit 1
    ctr_container "${NAME}"
    podman rm -f "${NAME}" >/dev/null 2>&1
    podman run -d --name "${NAME}" "${CTR_IMAGE}" /bin/sleep 120 >/dev/null 2>&1 || exit 1
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    id_before=$(podman inspect --format '{{.Id}}' "${NAME}" 2>/dev/null)
    podman restart -t 2 "${NAME}" >/tmp/ft_ctr_11_restart.log 2>&1
    restart_rc=$?
    id_after=$(podman inspect --format '{{.Id}}' "${NAME}" 2>/dev/null)
    status=$(podman inspect --format '{{.State.Status}}' "${NAME}" 2>/dev/null)
    kept=no
    [ -n "${id_before}" ] && [ "${id_before}" = "${id_after}" ] && kept=yes
    LOG_INFO "restart_rc=${restart_rc} id_before=${id_before} id_after=${id_after} status='${status}' kept=${kept}"

    assert_eq "restart=${restart_rc} same_id=${kept} status='${status}'" \
        "restart=0 same_id=yes status='running'" \
        "podman restart must reuse the same container id and bring ${NAME} back to running (J02)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    podman rm -f -t 0 "${NAME}" >/dev/null 2>&1
    rm -f /tmp/ft_ctr_11_restart.log
    ctr_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
