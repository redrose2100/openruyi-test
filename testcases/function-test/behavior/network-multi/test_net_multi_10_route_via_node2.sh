#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : network-multi E06: node1 reaches a subnet advertised by node2 through a static route
# @TC     : TC-FT-NETM-10

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=180
SUBNET=198.18.0.0/24
REMOTE_ADDR=198.18.0.1
RIF=ftm10

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd ip ping
    if [ -z "${NODE2_IPV4:-}" ]; then
        fixture_skip needs_2_machines "required=2 node2_ipv4=<empty>"
    fi
    P_SSH_CMD --node 2 --cmd "ip link del ${RIF} >/dev/null 2>&1; ip link add ${RIF} type dummy; ip addr add ${REMOTE_ADDR}/24 dev ${RIF}; ip link set ${RIF} up" >/tmp/ft_net_multi_10.remote 2>&1 ||
        { LOG_ERROR "Precondition failed: cannot create ${RIF} on node2: $(tr '\n' ' ' </tmp/ft_net_multi_10.remote)"; exit 1; }
    ip route del "${SUBNET}" >/dev/null 2>&1
    ip route add "${SUBNET}" via "${NODE2_IPV4}" || { LOG_ERROR "Precondition failed: cannot add route ${SUBNET} via ${NODE2_IPV4}"; exit 1; }
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    ping -c 3 -W 2 "${REMOTE_ADDR}" >/tmp/ft_net_multi_10.ping 2>&1
    ping_rc=$?
    route_line=$(ip route show "${SUBNET}" 2>/dev/null | head -n 1)
    LOG_INFO "route='${route_line}' ping_rc=${ping_rc} $(tail -n 2 /tmp/ft_net_multi_10.ping | tr '\n' ' ')"

    assert_rc "${ping_rc}" 0 "node1 must reach ${REMOTE_ADDR} through the route via node2 (E06)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    ip route del "${SUBNET}" >/dev/null 2>&1
    P_SSH_CMD --node 2 --cmd "ip link del ${RIF} >/dev/null 2>&1; true" >/dev/null 2>&1
    rm -f /tmp/ft_net_multi_10.remote /tmp/ft_net_multi_10.ping
    LOG_INFO "End to restore the test environment."
}

main "$@"
