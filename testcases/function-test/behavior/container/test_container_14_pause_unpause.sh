#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : container J02: pause freezes the container state and unpause restores running
# @TC     : TC-FT-CTR-14

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/container.sh"

EXECUTE_T=300
# 预估实测 <60s；预算余量留给首次 dnf 装包，单例不重启、不改引导。
NAME=ftbatch3_14

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    ctr_prepare
    ctr_image ftbatch3_14 || exit 1
    ctr_container "${NAME}"
    podman rm -f "${NAME}" >/dev/null 2>&1
    podman run -d --name "${NAME}" "${CTR_IMAGE}" /bin/sleep 120 >/dev/null 2>&1 || exit 1
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    podman pause "${NAME}" >/tmp/ft_ctr_14_pause.log 2>&1
    pause_rc=$?
    paused=$(podman inspect --format '{{.State.Status}}' "${NAME}" 2>/dev/null)
    podman unpause "${NAME}" >/dev/null 2>&1
    unpause_rc=$?
    resumed=$(podman inspect --format '{{.State.Status}}' "${NAME}" 2>/dev/null)
    LOG_INFO "pause_rc=${pause_rc} status_paused='${paused}' unpause_rc=${unpause_rc} status_resumed='${resumed}'"

    assert_eq "pause=${pause_rc} paused='${paused}' unpause=${unpause_rc} resumed='${resumed}'" \
        "pause=0 paused='paused' unpause=0 resumed='running'" \
        "podman pause/unpause must toggle ${NAME} between paused and running (J02)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    podman unpause "${NAME}" >/dev/null 2>&1
    podman rm -f -t 0 "${NAME}" >/dev/null 2>&1
    rm -f /tmp/ft_ctr_14_pause.log
    ctr_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
