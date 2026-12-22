#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : network E02: deleting a route rolls the lookup back to the default route
# @TC     : TC-FT-NET-09

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=120
NS=ftnet10
VH=ftv10h
VN=ftv10n

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd ip
    ip netns del "${NS}" >/dev/null 2>&1
    ip link del "${VH}" >/dev/null 2>&1
    ip netns add "${NS}" 2>/tmp/ft_net_10.netns || fixture_skip no_netns_support "ip netns add failed"
    ip link add "${VH}" type veth peer name "${VN}" || exit 1
    ip link set "${VN}" netns "${NS}"
    ip addr add 192.0.2.1/24 dev "${VH}"
    ip link set "${VH}" up
    ip -n "${NS}" addr add 192.0.2.2/24 dev "${VN}"
    ip -n "${NS}" link set "${VN}" up
    ip -n "${NS}" link set lo up
    ip -n "${NS}" route add default via 192.0.2.1
    ip -n "${NS}" route add 198.51.100.0/24 via 192.0.2.1
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    before=$(ip -n "${NS}" route show 198.51.100.0/24 2>/dev/null | head -n 1)
    ip -n "${NS}" route del 198.51.100.0/24 >/tmp/ft_net_10.del 2>&1
    del_rc=$?
    after=$(ip -n "${NS}" route get 198.51.100.9 2>&1 | head -n 1)
    LOG_INFO "del_rc=${del_rc} before='${before}' after='${after}'"

    case "${before}" in
    *"198.51.100.0/24"*) before_ok="yes" ;;
    *) before_ok="no" ;;
    esac
    case "${after}" in
    *"via 192.0.2.1"*"198.51.100.9"*|*"198.51.100.9"*"via 192.0.2.1"*) after_default="yes" ;;
    *) after_default="no" ;;
    esac
    assert_eq "del=${del_rc} before_specific=${before_ok} after_default=${after_default}" \
        "del=0 before_specific=yes after_default=yes" \
        "deleting 198.51.100.0/24 must make the destination fall back to the default route (E02)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    ip netns del "${NS}" >/dev/null 2>&1
    ip link del "${VH}" >/dev/null 2>&1
    rm -f /tmp/ft_net_10.netns /tmp/ft_net_10.del
    LOG_INFO "End to restore the test environment."
}

main "$@"
