#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : network-multi E06: node2 reaches node1's source address
# @TC     : TC-FT-NETM-02

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=120

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd ip ping
    if [ -z "${NODE2_IPV4:-}" ]; then
        fixture_skip needs_2_machines "required=2 node2_ipv4=<empty>"
    fi
    LOCAL_IP=$(ip -4 route get "${NODE2_IPV4}" 2>/dev/null |
        awk '{for (i = 1; i <= NF; i++) if ($i == "src") {print $(i + 1); exit}}')
    [ -n "${LOCAL_IP}" ] || { LOG_ERROR "Precondition failed: cannot determine node1 source address toward ${NODE2_IPV4}"; exit 1; }
    LOG_INFO "node1 source address: ${LOCAL_IP}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    P_SSH_CMD --node 2 --cmd "ping -c 3 -W 2 ${LOCAL_IP}" >/tmp/ft_net_multi_02.ping 2>&1
    ping_rc=$?
    LOG_INFO "remote_ping_rc=${ping_rc} $(tail -n 2 /tmp/ft_net_multi_02.ping | tr '\n' ' ')"

    assert_rc "${ping_rc}" 0 "node2 must ping node1 ${LOCAL_IP} (E06)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -f /tmp/ft_net_multi_02.ping
    LOG_INFO "End to restore the test environment."
}

main "$@"
