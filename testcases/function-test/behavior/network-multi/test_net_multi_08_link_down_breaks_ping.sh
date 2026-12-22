#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : network-multi E06: bringing node2's primary link down breaks connectivity
# @TC     : TC-FT-NETM-08

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=180
IF2=""

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd ip ping
    if [ -z "${NODE2_IPV4:-}" ]; then
        fixture_skip needs_2_machines "required=2 node2_ipv4=<empty>"
    fi
    P_SSH_CMD --node 2 --cmd "ip -4 route show default | awk '{print \$5; exit}'" >/tmp/ft_net_multi_08.if 2>&1
    IF2=$(tail -n 1 /tmp/ft_net_multi_08.if)
    [ -n "${IF2}" ] || { LOG_ERROR "Precondition failed: cannot determine node2 primary interface"; exit 1; }
    LOG_INFO "node2 primary interface: ${IF2}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    # 先排好 15 秒后的恢复动作，再断链路；否则 SSH 断开后没有回程通道把它拉起来。
    # 放后台执行：链路一断 SSH 会话即失效，前台等待会把断网窗口吃掉。
    P_SSH_CMD --node 2 --cmd "nohup sh -c 'sleep 15; ip link set dev ${IF2} up' >/dev/null 2>&1 & ip link set dev ${IF2} down" >/dev/null 2>&1 &
    sleep 3
    ping -c 3 -W 1 "${NODE2_IPV4}" >/tmp/ft_net_multi_08.ping 2>&1
    ping_rc=$?
    sleep 8
    LOG_INFO "ping_during_down_rc=${ping_rc} $(tail -n 2 /tmp/ft_net_multi_08.ping | tr '\n' ' ')"

    if [ "${ping_rc}" -eq 0 ]; then
        reachable=yes
    else
        reachable=no
    fi
    assert_eq "reachable_while_down=${reachable}" \
        "reachable_while_down=no" \
        "node2 must be unreachable while ${IF2} is down (E06)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    if [ -n "${IF2}" ]; then
        P_SSH_CMD --node 2 --cmd "ip link set dev ${IF2} up" >/dev/null 2>&1
    fi
    rm -f /tmp/ft_net_multi_08.if /tmp/ft_net_multi_08.ping
    LOG_INFO "End to restore the test environment."
}

main "$@"
