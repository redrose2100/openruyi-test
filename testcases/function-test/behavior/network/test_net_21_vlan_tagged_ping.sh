#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : network E05: ping over a VLAN 300 between two namespaces
# @TC     : TC-FT-NET-21

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=180
NS1=ftnet27a
NS2=ftnet27b
VA=ftv27a
VB=ftv27b

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd ip
    ip netns del "${NS1}" >/dev/null 2>&1
    ip netns del "${NS2}" >/dev/null 2>&1
    ip link del "${VA}" >/dev/null 2>&1
    ip netns add "${NS1}" 2>/tmp/ft_net_27.netns || fixture_skip no_netns_support "ip netns add failed"
    ip netns add "${NS2}" >/dev/null 2>&1 || exit 1
    ip link add "${VA}" type veth peer name "${VB}" || exit 1
    ip link set "${VA}" netns "${NS1}"
    ip link set "${VB}" netns "${NS2}"
    ip -n "${NS1}" link add link "${VA}" name "${VA}.300" type vlan id 300 || exit 1
    ip -n "${NS2}" link add link "${VB}" name "${VB}.300" type vlan id 300 || exit 1
    ip -n "${NS1}" addr add 192.0.2.101/24 dev "${VA}.300"
    ip -n "${NS2}" addr add 192.0.2.102/24 dev "${VB}.300"
    ip -n "${NS1}" link set "${VA}" up
    ip -n "${NS2}" link set "${VB}" up
    ip -n "${NS1}" link set "${VA}.300" up
    ip -n "${NS2}" link set "${VB}.300" up
    ip -n "${NS1}" link set lo up
    ip -n "${NS2}" link set lo up
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    ip netns exec "${NS1}" ping -c 3 -W 2 192.0.2.102 >/tmp/ft_net_27.ping 2>&1
    ping_rc=$?
    LOG_INFO "ping_rc=${ping_rc} $(tail -n 2 /tmp/ft_net_27.ping | tr '\n' ' ')"

    assert_rc "${ping_rc}" 0 "VLAN 300 must carry ICMP between the two namespaces (E05)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    ip netns del "${NS1}" >/dev/null 2>&1
    ip netns del "${NS2}" >/dev/null 2>&1
    ip link del "${VA}" >/dev/null 2>&1
    rm -f /tmp/ft_net_27.netns /tmp/ft_net_27.ping
    LOG_INFO "End to restore the test environment."
}

main "$@"
