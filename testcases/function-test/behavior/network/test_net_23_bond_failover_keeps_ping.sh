#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : network E05: active-backup failover keeps ICMP alive when one slave goes down
# @TC     : TC-FT-NET-23

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=240
BOND=ftb31
P1=ftp31a
P2=ftp31b
Q1=ftq31a
Q2=ftq31b
NS=ftnet31

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd ip
    ip netns del "${NS}" >/dev/null 2>&1
    ip link del "${BOND}" >/dev/null 2>&1
    ip link del "${P1}" >/dev/null 2>&1
    ip link del "${P2}" >/dev/null 2>&1
    ip link add "${BOND}" type bond mode active-backup miimon 100 || exit 1
    ip link add "${P1}" type veth peer name "${Q1}" || exit 1
    ip link add "${P2}" type veth peer name "${Q2}" || exit 1
    ip netns add "${NS}" 2>/tmp/ft_net_31.netns || fixture_skip no_netns_support "ip netns add failed"
    ip link set "${Q1}" netns "${NS}"
    ip link set "${Q2}" netns "${NS}"
    for _p in "${P1}" "${P2}"; do
        ip link set "${_p}" down
        ip link set "${_p}" master "${BOND}"
        ip link set "${_p}" up
    done
    ip addr add 192.0.2.200/24 dev "${BOND}"
    ip link set "${BOND}" up
    ip -n "${NS}" addr add 192.0.2.201/24 dev "${Q1}"
    ip -n "${NS}" addr add 192.0.2.202/24 dev "${Q2}"
    ip -n "${NS}" link set "${Q1}" up
    ip -n "${NS}" link set "${Q2}" up
    ip -n "${NS}" link set lo up
    sleep 2
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    ping -c 3 -W 2 192.0.2.201 >/tmp/ft_net_31.before 2>&1
    before_rc=$?
    active_before=$(cat /sys/class/net/"${BOND}"/bonding/active_slave 2>/dev/null)
    if [ "${active_before}" = "${P1}" ]; then
        ip link set "${P1}" down
    else
        ip link set "${P2}" down
    fi
    sleep 2
    ping -c 3 -W 2 192.0.2.201 >/tmp/ft_net_31.after 2>&1
    after_rc=$?
    active_after=$(cat /sys/class/net/"${BOND}"/bonding/active_slave 2>/dev/null)
    LOG_INFO "before_rc=${before_rc} active_before=${active_before} after_rc=${after_rc} active_after=${active_after}"

    before_ok=no
    after_ok=no
    [ "${before_rc}" -eq 0 ] && before_ok=yes
    [ "${after_rc}" -eq 0 ] && after_ok=yes
    assert_eq "before_failover=${before_ok} after_failover=${after_ok}" \
        "before_failover=yes after_failover=yes" \
        "an active-backup bond must keep ICMP reachable after one slave goes down (E05)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    ip link set "${P1}" up >/dev/null 2>&1
    ip link set "${P2}" up >/dev/null 2>&1
    ip netns del "${NS}" >/dev/null 2>&1
    ip link del "${BOND}" >/dev/null 2>&1
    ip link del "${P1}" >/dev/null 2>&1
    ip link del "${P2}" >/dev/null 2>&1
    rm -f /tmp/ft_net_31.netns /tmp/ft_net_31.before /tmp/ft_net_31.after
    LOG_INFO "End to restore the test environment."
}

main "$@"
