#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : network-multi E06: connectivity recovers automatically after a short link outage
# @TC     : TC-FT-NETM-09

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=240
IF2=""

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd ip ping
    if [ -z "${NODE2_IPV4:-}" ]; then
        fixture_skip needs_2_machines "required=2 node2_ipv4=<empty>"
    fi
    P_SSH_CMD --node 2 --cmd "ip -4 route show default | awk '{print \$5; exit}'" >/tmp/ft_net_multi_09.if 2>&1
    IF2=$(tail -n 1 /tmp/ft_net_multi_09.if)
    [ -n "${IF2}" ] || { LOG_ERROR "Precondition failed: cannot determine node2 primary interface"; exit 1; }
    LOG_INFO "node2 primary interface: ${IF2}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    P_SSH_CMD --node 2 --cmd "nohup sh -c 'sleep 4; ip link set dev ${IF2} up' >/dev/null 2>&1 & ip link set dev ${IF2} down" >/dev/null 2>&1 &
    # 等链路恢复 + 邻居表重新收敛，再验证"恢复后仍连通"。
    sleep 18
    ping -c 3 -W 2 "${NODE2_IPV4}" >/tmp/ft_net_multi_09.ping 2>&1
    ping_rc=$?
    LOG_INFO "ping_after_recovery_rc=${ping_rc} $(tail -n 2 /tmp/ft_net_multi_09.ping | tr '\n' ' ')"

    assert_rc "${ping_rc}" 0 "node1 must reach node2 again after ${IF2} is brought back up (E06)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    if [ -n "${IF2}" ]; then
        P_SSH_CMD --node 2 --cmd "ip link set dev ${IF2} up" >/dev/null 2>&1
    fi
    rm -f /tmp/ft_net_multi_09.if /tmp/ft_net_multi_09.ping
    LOG_INFO "End to restore the test environment."
}

main "$@"
