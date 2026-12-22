#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : network-multi E06: ten consecutive ICMP probes to node2 see no loss
# @TC     : TC-FT-NETM-06

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=120

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd ip ping
    if [ -z "${NODE2_IPV4:-}" ]; then
        fixture_skip needs_2_machines "required=2 node2_ipv4=<empty>"
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    ping -c 10 -i 0.2 -W 2 "${NODE2_IPV4}" >/tmp/ft_net_multi_06.ping 2>&1
    ping_rc=$?
    loss_line=$(grep -oE '[0-9]+(\.[0-9]+)?% packet loss' /tmp/ft_net_multi_06.ping | head -n 1)
    received=$(grep -oE '[0-9]+ received' /tmp/ft_net_multi_06.ping | grep -oE '^[0-9]+' | head -n 1)
    LOG_INFO "ping_rc=${ping_rc} loss='${loss_line}' received=${received:-0}"

    no_loss=no
    case "${loss_line}" in
    "0% packet loss"|"0.0% packet loss") no_loss=yes ;;
    esac
    assert_eq "loss=${no_loss} received=${received:-0}" \
        "loss=yes received=10" \
        "10 probes to node2 must all be answered with zero packet loss (E06)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -f /tmp/ft_net_multi_06.ping
    LOG_INFO "End to restore the test environment."
}

main "$@"
