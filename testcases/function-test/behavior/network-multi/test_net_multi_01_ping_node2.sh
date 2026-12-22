#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : network-multi E06: node1 reaches node2 over the allocated network
# @TC     : TC-FT-NETM-01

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
    P_SSH_CMD --node 2 --cmd "true" >/tmp/ft_net_multi_01.reach 2>&1 || {
        LOG_ERROR "Precondition failed: NODE2_IPV4=${NODE2_IPV4} configured but P_SSH_CMD --node 2 failed: $(tr '\n' ' ' </tmp/ft_net_multi_01.reach)"
        exit 1
    }
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    ping -c 3 -W 2 "${NODE2_IPV4}" >/tmp/ft_net_multi_01.ping 2>&1
    ping_rc=$?
    LOG_INFO "ping_rc=${ping_rc} $(tail -n 2 /tmp/ft_net_multi_01.ping | tr '\n' ' ')"

    assert_rc "${ping_rc}" 0 "node1 must ping node2 ${NODE2_IPV4} (E06)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -f /tmp/ft_net_multi_01.reach /tmp/ft_net_multi_01.ping
    LOG_INFO "End to restore the test environment."
}

main "$@"
