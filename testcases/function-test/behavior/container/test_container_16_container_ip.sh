#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : container J03: a container attached to the user network gets an IP inside its subnet
# @TC     : TC-FT-CTR-16

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/container.sh"

EXECUTE_T=300
# 预估实测 <60s；预算余量留给首次 dnf 装包，单例不重启、不改引导。
NET=ftbatch3_16_net
NAME=ftbatch3_16
SUBNET=10.88.78.0/24
PREFIX=10.88.78.

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    ctr_prepare
    ctr_image ftbatch3_16 || exit 1
    ctr_network "${NET}"
    ctr_container "${NAME}"
    podman network rm -f "${NET}" >/dev/null 2>&1
    podman rm -f "${NAME}" >/dev/null 2>&1
    podman network create --subnet "${SUBNET}" "${NET}" >/dev/null 2>&1 || exit 1
    podman run -d --name "${NAME}" --network "${NET}" "${CTR_IMAGE}" /bin/sleep 120 >/dev/null 2>&1 || exit 1
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    ip_addr=$(podman inspect --format "{{(index .NetworkSettings.Networks \"${NET}\").IPAddress}}" "${NAME}" 2>/dev/null)
    in_subnet=no
    case "${ip_addr}" in
    "${PREFIX}"*) in_subnet=yes ;;
    esac
    LOG_INFO "network=${NET} container=${NAME} ip='${ip_addr}' in_subnet=${in_subnet}"

    assert_eq "ip='${ip_addr}' in_subnet=${in_subnet}" \
        "ip='${ip_addr}' in_subnet=yes" \
        "the container must receive an address inside ${SUBNET} from the user network (J03)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    podman rm -f -t 0 "${NAME}" >/dev/null 2>&1
    podman network rm -f "${NET}" >/dev/null 2>&1
    ctr_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
