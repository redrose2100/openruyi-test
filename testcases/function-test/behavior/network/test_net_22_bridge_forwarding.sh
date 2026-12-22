#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : network E05: a Linux bridge forwards ICMP between two namespaces
# @TC     : TC-FT-NET-22

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=180
BR=ftbr28
NS1=ftnet28a
NS2=ftnet28b
P1=ftp28h1
P2=ftp28h2
Q1=ftq28a
Q2=ftq28b

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd ip
    ip netns del "${NS1}" >/dev/null 2>&1
    ip netns del "${NS2}" >/dev/null 2>&1
    ip link del "${BR}" >/dev/null 2>&1
    ip link del "${P1}" >/dev/null 2>&1
    ip link add "${BR}" type bridge || exit 1
    ip link set "${BR}" up
    ip netns add "${NS1}" 2>/tmp/ft_net_28.netns || fixture_skip no_netns_support "ip netns add failed"
    ip netns add "${NS2}" >/dev/null 2>&1 || exit 1
    ip link add "${P1}" type veth peer name "${Q1}" || exit 1
    ip link add "${P2}" type veth peer name "${Q2}" || exit 1
    ip link set "${Q1}" netns "${NS1}"
    ip link set "${Q2}" netns "${NS2}"
    ip link set "${P1}" master "${BR}"
    ip link set "${P2}" master "${BR}"
    ip link set "${P1}" up
    ip link set "${P2}" up
    ip -n "${NS1}" addr add 192.0.2.111/24 dev "${Q1}"
    ip -n "${NS2}" addr add 192.0.2.112/24 dev "${Q2}"
    ip -n "${NS1}" link set "${Q1}" up
    ip -n "${NS2}" link set "${Q2}" up
    ip -n "${NS1}" link set lo up
    ip -n "${NS2}" link set lo up
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    ip netns exec "${NS1}" ping -c 3 -W 2 192.0.2.112 >/tmp/ft_net_28.ping 2>&1
    ping_rc=$?
    ports=$(bridge link show 2>/dev/null | grep -cE "master ${BR}")
    LOG_INFO "ping_rc=${ping_rc} bridge_ports=${ports} $(tail -n 2 /tmp/ft_net_28.ping | tr '\n' ' ')"

    assert_rc "${ping_rc}" 0 "bridge ${BR} must forward ICMP from 192.0.2.111 to 192.0.2.112 (E05)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    ip netns del "${NS1}" >/dev/null 2>&1
    ip netns del "${NS2}" >/dev/null 2>&1
    ip link del "${BR}" >/dev/null 2>&1
    ip link del "${P1}" >/dev/null 2>&1
    ip link del "${P2}" >/dev/null 2>&1
    rm -f /tmp/ft_net_28.netns /tmp/ft_net_28.ping
    LOG_INFO "End to restore the test environment."
}

main "$@"
