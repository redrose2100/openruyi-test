#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : container J03: podman network create publishes a bridge network with its subnet
# @TC     : TC-FT-CTR-15

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/container.sh"

EXECUTE_T=300
# 预估实测 <60s；预算余量留给首次 dnf 装包，单例不重启、不改引导。
NET=ftbatch3_15_net
SUBNET=10.88.77.0/24

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    ctr_prepare
    ctr_network "${NET}"
    podman network rm -f "${NET}" >/dev/null 2>&1
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    podman network create --subnet "${SUBNET}" "${NET}" >/tmp/ft_ctr_15_net.log 2>&1
    create_rc=$?
    driver=$(podman network inspect --format '{{.Driver}}' "${NET}" 2>/dev/null)
    subnet=$(podman network inspect --format '{{range .Subnets}}{{.Subnet}} {{end}}' "${NET}" 2>/dev/null | tr -d '\n' | sed 's/[[:space:]]*$//')
    LOG_INFO "create_rc=${create_rc} driver='${driver}' subnet='${subnet}' err=$(tail -n 2 /tmp/ft_ctr_15_net.log | tr '\n' '|')"

    assert_eq "create=${create_rc} driver='${driver}' subnet='${subnet}'" \
        "create=0 driver='bridge' subnet='${SUBNET}'" \
        "podman network create must register a bridge network holding ${SUBNET} (J03)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    podman network rm -f "${NET}" >/dev/null 2>&1
    rm -f /tmp/ft_ctr_15_net.log
    ctr_cleanup
    LOG_INFO "End to restore the test environment."
}

main "$@"
