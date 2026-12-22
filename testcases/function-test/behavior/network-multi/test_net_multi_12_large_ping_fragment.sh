#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : network-multi E06: a 2048-byte ICMP payload is delivered over node1->node2
# @TC     : TC-FT-NETM-12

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
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    ping -c 2 -s 2048 -W 3 "${NODE2_IPV4}" >/tmp/ft_net_multi_12.ping 2>&1
    ping_rc=$?
    LOG_INFO "ping_rc=${ping_rc} $(tail -n 2 /tmp/ft_net_multi_12.ping | tr '\n' ' ')"

    assert_rc "${ping_rc}" 0 "a 2048-byte ICMP payload must be delivered to node2 (E06)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -f /tmp/ft_net_multi_12.ping
    LOG_INFO "End to restore the test environment."
}

main "$@"
