#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : network E02: ip route save/restore brings the table back to the snapshot
# @TC     : TC-FT-NET-10

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=120
NS=ftnet11
VH=ftv11h
VN=ftv11n

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd ip
    ip netns del "${NS}" >/dev/null 2>&1
    ip link del "${VH}" >/dev/null 2>&1
    ip netns add "${NS}" 2>/tmp/ft_net_11.netns || fixture_skip no_netns_support "ip netns add failed"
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

    ip -n "${NS}" route save >/tmp/ft_net_11.routes 2>/tmp/ft_net_11.save
    save_rc=$?
    ip -n "${NS}" route add 198.51.100.0/24 via 192.0.2.1
    ip -n "${NS}" route flush table main
    ip -n "${NS}" route restore </tmp/ft_net_11.routes >/tmp/ft_net_11.restore 2>&1
    restore_rc=$?
    default_back=$(ip -n "${NS}" route show default 2>/dev/null | head -n 1)
    extra=$(ip -n "${NS}" route show 198.51.100.0/24 2>/dev/null | head -n 1)
    LOG_INFO "save=${save_rc} restore=${restore_rc} default='${default_back}' extra='${extra}'"

    case "${default_back}" in
    "default via 192.0.2.1"*) default_ok="yes" ;;
    *) default_ok="no" ;;
    esac
    extra_state=${extra:-absent}
    assert_eq "save=${save_rc} restore=${restore_rc} default=${default_ok} extra=${extra_state}" \
        "save=0 restore=0 default=yes extra=absent" \
        "route restore must reproduce the snapshot and drop routes added after it (E02)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    ip netns del "${NS}" >/dev/null 2>&1
    ip link del "${VH}" >/dev/null 2>&1
    rm -f /tmp/ft_net_11.netns /tmp/ft_net_11.routes /tmp/ft_net_11.save /tmp/ft_net_11.restore
    LOG_INFO "End to restore the test environment."
}

main "$@"
