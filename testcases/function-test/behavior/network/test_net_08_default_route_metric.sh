#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : network E02: the lower-metric default route wins and the other takes over
# @TC     : TC-FT-NET-08

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=120
NS=ftnet09
VH=ftv09h
VN=ftv09n

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd ip
    ip netns del "${NS}" >/dev/null 2>&1
    ip link del "${VH}" >/dev/null 2>&1
    ip netns add "${NS}" 2>/tmp/ft_net_09.netns || fixture_skip no_netns_support "ip netns add failed"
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

    ip -n "${NS}" route add default via 192.0.2.1 metric 100
    ip -n "${NS}" route add default via 192.0.2.254 metric 200
    primary=$(ip -n "${NS}" route get 203.0.113.10 2>&1 | head -n 1)
    ip -n "${NS}" route del default via 192.0.2.1 metric 100
    fallback=$(ip -n "${NS}" route get 203.0.113.10 2>&1 | head -n 1)
    LOG_INFO "primary='${primary}' fallback='${fallback}'"

    case "${primary}" in
    *"via 192.0.2.1"*) primary_ok="yes" ;;
    *) primary_ok="no" ;;
    esac
    case "${fallback}" in
    *"via 192.0.2.254"*) fallback_ok="yes" ;;
    *) fallback_ok="no" ;;
    esac
    assert_eq "metric100=${primary_ok} metric200=${fallback_ok}" \
        "metric100=yes metric200=yes" \
        "routing must prefer metric 100 and fall back to metric 200 after it is removed (E02)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    ip netns del "${NS}" >/dev/null 2>&1
    ip link del "${VH}" >/dev/null 2>&1
    rm -f /tmp/ft_net_09.netns
    LOG_INFO "End to restore the test environment."
}

main "$@"
