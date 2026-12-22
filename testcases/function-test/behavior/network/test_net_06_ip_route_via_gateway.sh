#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : network E02: a route added in a namespace is used immediately
# @TC     : TC-FT-NET-06

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=120
NS=ftnet07
VH=ftv07h
VN=ftv07n

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd ip
    ip netns del "${NS}" >/dev/null 2>&1
    ip link del "${VH}" >/dev/null 2>&1
    ip netns add "${NS}" 2>/tmp/ft_net_07.netns || fixture_skip no_netns_support "ip netns add failed"
    ip link add "${VH}" type veth peer name "${VN}" || exit 1
    ip link set "${VN}" netns "${NS}"
    ip addr add 192.0.2.1/24 dev "${VH}"
    ip link set "${VH}" up
    ip -n "${NS}" addr add 192.0.2.2/24 dev "${VN}"
    ip -n "${NS}" link set "${VN}" up
    ip -n "${NS}" link set lo up
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    ip -n "${NS}" route add 198.51.100.0/24 via 192.0.2.1 >/tmp/ft_net_07.add 2>&1
    add_rc=$?
    route_get=$(ip -n "${NS}" route get 198.51.100.9 2>&1 | head -n 1)
    LOG_INFO "add_rc=${add_rc} route_get='${route_get}'"

    case "${route_get}" in
    *"via 192.0.2.1"*) via_ok="yes" ;;
    *) via_ok="no" ;;
    esac
    assert_eq "add=${add_rc} via_gateway=${via_ok}" \
        "add=0 via_gateway=yes" \
        "a newly added 198.51.100.0/24 route must select 192.0.2.1 immediately (E02)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    ip netns del "${NS}" >/dev/null 2>&1
    ip link del "${VH}" >/dev/null 2>&1
    rm -f /tmp/ft_net_07.netns /tmp/ft_net_07.add
    LOG_INFO "End to restore the test environment."
}

main "$@"
