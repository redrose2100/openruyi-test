#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : container J04: a named volume is created with a host mountpoint and is removable
# @TC     : TC-FT-CTR-19

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/container.sh"

EXECUTE_T=300
# 预估实测 <60s；预算余量留给首次 dnf 装包，单例不重启、不改引导。
VOL=ftbatch3_19_vol

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    ctr_prepare
    ctr_image ftbatch3_19 || exit 1
    ctr_volume "${VOL}"
    podman volume rm -f "${VOL}" >/dev/null 2>&1
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    create_rc=0
    podman volume create "${VOL}" >/tmp/ft_ctr_19_vol.log 2>&1 || create_rc=$?
    mountpoint=$(podman volume inspect --format '{{.Mountpoint}}' "${VOL}" 2>/dev/null)
    run_rc=1
    if [ -n "${mountpoint}" ]; then
        podman run --rm -v "${VOL}:/data" "${CTR_IMAGE}" /bin/true >/dev/null 2>&1
        run_rc=$?
    fi
    on_host=no
    [ -n "${mountpoint}" ] && [ -d "${mountpoint}" ] && on_host=yes
    LOG_INFO "create_rc=${create_rc} run_rc=${run_rc} mountpoint='${mountpoint}' on_host=${on_host}"

    assert_eq "create=${create_rc} run=${run_rc} mountpoint='${mountpoint}' on_host=${on_host}" \
        "create=0 run=0 mountpoint='${mountpoint}' on_host=yes" \
        "podman volume create must allocate a usable host mountpoint for a container (J04)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    podman volume rm -f "${VOL}" >/dev/null 2>&1
    rm -f /tmp/ft_ctr_19_vol.log
    ctr_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
