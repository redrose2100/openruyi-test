#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : network-multi E06: node1 reaches node2 over the allocated IPv6 address
# @TC     : TC-FT-NETM-05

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
    if [ -z "${NODE2_IPV6:-}" ]; then
        fixture_skip no_ipv6 "node2_ipv6=<empty>, platform did not allocate IPv6"
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    ping -6 -c 3 -W 2 "${NODE2_IPV6}" >/tmp/ft_net_multi_05.ping 2>&1
    ping_rc=$?
    LOG_INFO "ping_rc=${ping_rc} $(tail -n 2 /tmp/ft_net_multi_05.ping | tr '\n' ' ')"

    assert_rc "${ping_rc}" 0 "node1 must ping node2 IPv6 ${NODE2_IPV6} (E06)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -f /tmp/ft_net_multi_05.ping
    LOG_INFO "End to restore the test environment."
}

main "$@"
