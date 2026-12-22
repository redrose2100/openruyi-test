#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : container J02: a detached sleep container is visible as running by name
# @TC     : TC-FT-CTR-08

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/container.sh"

EXECUTE_T=300
# 预估实测 <60s；预算余量留给首次 dnf 装包，单例不重启、不改引导。
NAME=ftbatch3_08

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    ctr_prepare
    ctr_image ftbatch3_08 || exit 1
    ctr_container "${NAME}"
    podman rm -f "${NAME}" >/dev/null 2>&1
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    podman run -d --name "${NAME}" "${CTR_IMAGE}" /bin/sleep 60 >/tmp/ft_ctr_08_run.log 2>&1
    create_rc=$?
    status=$(podman inspect --format '{{.State.Status}}' "${NAME}" 2>/dev/null)
    running=$(podman ps --format '{{.Names}}' 2>/dev/null | grep -cxF -- "${NAME}")
    LOG_INFO "create_rc=${create_rc} status='${status}' running=${running}"

    assert_eq "create_rc=${create_rc} status='${status}' running=${running}" \
        "create_rc=0 status='running' running=1" \
        "podman run -d must leave ${NAME} in State.Status=running and in podman ps (J02)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    podman rm -f -t 0 "${NAME}" >/dev/null 2>&1
    rm -f /tmp/ft_ctr_08_run.log
    ctr_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
