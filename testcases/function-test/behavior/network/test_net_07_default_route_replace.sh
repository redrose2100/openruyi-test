#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : network E02: replacing the default route switches the selected gateway
# @TC     : TC-FT-NET-07

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=120
NS=ftnet08
VH=ftv08h
VN=ftv08n

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd ip
    ip netns del "${NS}" >/dev/null 2>&1
    ip link del "${VH}" >/dev/null 2>&1
    ip netns add "${NS}" 2>/tmp/ft_net_08.netns || fixture_skip no_netns_support "ip netns add failed"
    ip link add "${VH}" type veth peer name "${VN}" || exit 1
    ip link set "${VN}" netns "${NS}"
    ip addr add 192.0.2.1/24 dev "${VH}"
    ip link set "${VH}" up
    ip -n "${NS}" addr add 192.0.2.2/24 dev "${VN}"
    ip -n "${NS}" link set "${VN}" up
    ip -n "${NS}" link set lo up
    ip -n "${NS}" route add default via 192.0.2.1
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    before=$(ip -n "${NS}" route get 203.0.113.9 2>&1 | head -n 1)
    ip -n "${NS}" route replace default via 192.0.2.254 >/tmp/ft_net_08.replace 2>&1
    replace_rc=$?
    after=$(ip -n "${NS}" route get 203.0.113.9 2>&1 | head -n 1)
    LOG_INFO "replace_rc=${replace_rc} before='${before}' after='${after}'"

    case "${before}" in
    *"via 192.0.2.1"*) before_ok="yes" ;;
    *) before_ok="no" ;;
    esac
    case "${after}" in
    *"via 192.0.2.254"*) after_ok="yes" ;;
    *) after_ok="no" ;;
    esac
    assert_eq "replace=${replace_rc} before_gw1=${before_ok} after_gw254=${after_ok}" \
        "replace=0 before_gw1=yes after_gw254=yes" \
        "default route replace must switch the gateway used for a new destination (E02)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    ip netns del "${NS}" >/dev/null 2>&1
    ip link del "${VH}" >/dev/null 2>&1
    rm -f /tmp/ft_net_08.netns /tmp/ft_net_08.replace
    LOG_INFO "End to restore the test environment."
}

main "$@"
