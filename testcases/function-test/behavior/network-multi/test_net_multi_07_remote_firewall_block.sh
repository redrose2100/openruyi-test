#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : network-multi E06: a node2 firewall drop really blocks node1, removal reopens
# @TC     : TC-FT-NETM-07

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=240
PORT=18091

function local_probe() {
    python3 -c "
import socket
s = socket.create_connection(('${NODE2_IPV4}', ${PORT}), 3)
s.sendall(b'GET / HTTP/1.0\r\n\r\n')
s.recv(32)
s.close()
" >/dev/null 2>&1
    printf '%s' "$?"
}

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd ip ping python3
    if [ -z "${NODE2_IPV4:-}" ]; then
        fixture_skip needs_2_machines "required=2 node2_ipv4=<empty>"
    fi
    P_SSH_CMD --node 2 --cmd "command -v nft >/dev/null 2>&1 || dnf -y install nftables" >/tmp/ft_net_multi_07.nft 2>&1 ||
        { LOG_ERROR "Precondition failed: cannot install nftables on node2: $(tr '\n' ' ' </tmp/ft_net_multi_07.nft)"; exit 1; }
    P_SSH_CMD --node 2 --cmd "if systemctl is-active --quiet firewalld; then firewall-cmd --add-port=${PORT}/tcp >/dev/null 2>&1; fi; nft delete table inet ftm07 >/dev/null 2>&1; pkill -f '[h]ttp.server ${PORT}' >/dev/null 2>&1; nohup python3 -m http.server ${PORT} --bind 0.0.0.0 >/tmp/ft_net_multi_07.log 2>&1 & sleep 1; true" >/dev/null 2>&1 ||
        { LOG_ERROR "Precondition failed: cannot start TCP service on node2"; exit 1; }
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    baseline_rc=$(local_probe)
    P_SSH_CMD --node 2 --cmd "nft add table inet ftm07; nft 'add chain inet ftm07 input { type filter hook input priority -10; policy accept; }'; nft add rule inet ftm07 input tcp dport ${PORT} drop" >/tmp/ft_net_multi_07.rule 2>&1
    rule_rc=$?
    blocked_rc=$(local_probe)
    P_SSH_CMD --node 2 --cmd "nft delete table inet ftm07" >/dev/null 2>&1
    reopened_rc=$(local_probe)
    LOG_INFO "baseline_rc=${baseline_rc} rule_rc=${rule_rc} blocked_rc=${blocked_rc} reopened_rc=${reopened_rc}"

    baseline=no
    blocked=no
    reopened=no
    [ "${baseline_rc}" -eq 0 ] && baseline=yes
    [ "${rule_rc}" -eq 0 ] && [ "${blocked_rc}" -ne 0 ] && blocked=yes
    [ "${reopened_rc}" -eq 0 ] && reopened=yes
    assert_eq "baseline=${baseline} blocked=${blocked} reopened=${reopened}" \
        "baseline=yes blocked=yes reopened=yes" \
        "a drop rule on node2:${PORT} must block node1 and its removal must allow it again (E06)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    P_SSH_CMD --node 2 --cmd "nft delete table inet ftm07 >/dev/null 2>&1; pkill -f '[h]ttp.server ${PORT}' >/dev/null 2>&1; if systemctl is-active --quiet firewalld; then firewall-cmd --remove-port=${PORT}/tcp >/dev/null 2>&1; fi; true" >/dev/null 2>&1
    rm -f /tmp/ft_net_multi_07.nft /tmp/ft_net_multi_07.rule
    LOG_INFO "End to restore the test environment."
}

main "$@"
