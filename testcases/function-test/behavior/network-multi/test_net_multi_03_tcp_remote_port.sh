#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : network-multi E06: a TCP service on node2 answers node1 with HTTP
# @TC     : TC-FT-NETM-03

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=180
PORT=18090

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd ip ping python3
    if [ -z "${NODE2_IPV4:-}" ]; then
        fixture_skip needs_2_machines "required=2 node2_ipv4=<empty>"
    fi
    P_SSH_CMD --node 2 --cmd "if systemctl is-active --quiet firewalld; then firewall-cmd --add-port=${PORT}/tcp >/dev/null 2>&1; fi; pkill -f '[h]ttp.server ${PORT}' >/dev/null 2>&1; nohup python3 -m http.server ${PORT} --bind 0.0.0.0 >/tmp/ft_net_multi_03.log 2>&1 & sleep 1; true" >/tmp/ft_net_multi_03.start 2>&1 ||
        { LOG_ERROR "Precondition failed: cannot start TCP service on node2: $(tr '\n' ' ' </tmp/ft_net_multi_03.start)"; exit 1; }
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    response=$(python3 -c "
import socket
s = socket.create_connection(('${NODE2_IPV4}', ${PORT}), 5)
s.sendall(b'GET / HTTP/1.0\r\n\r\n')
print(s.recv(64).decode('latin1').splitlines()[0])
s.close()
" 2>/tmp/ft_net_multi_03.err)
    client_rc=$?
    LOG_INFO "client_rc=${client_rc} response='${response}' err=$(tr '\n' ' ' </tmp/ft_net_multi_03.err)"

    case "${response}" in
    *"200 OK"*) served="yes" ;;
    *) served="no" ;;
    esac
    assert_eq "client=${client_rc} http_200=${served}" \
        "client=0 http_200=yes" \
        "node1 must complete a TCP request to node2:${PORT} and receive HTTP 200 (E06)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    P_SSH_CMD --node 2 --cmd "pkill -f '[h]ttp.server ${PORT}' >/dev/null 2>&1; if systemctl is-active --quiet firewalld; then firewall-cmd --remove-port=${PORT}/tcp >/dev/null 2>&1; fi; true" >/dev/null 2>&1
    rm -f /tmp/ft_net_multi_03.start /tmp/ft_net_multi_03.err
    LOG_INFO "End to restore the test environment."
}

main "$@"
