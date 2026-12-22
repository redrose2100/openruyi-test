#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : network-multi E06: a 256 KiB payload arrives at node2 byte-identical
# @TC     : TC-FT-NETM-11

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=240
PORT=18092
TEST_DIR=/tmp/ft_net_multi_11
REMOTE_FILE=/tmp/ft_net_multi_11.bin

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd ip ping python3 base64 sha256sum
    if [ -z "${NODE2_IPV4:-}" ]; then
        fixture_skip needs_2_machines "required=2 node2_ipv4=<empty>"
    fi
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    head -c 262144 /dev/urandom >"${TEST_DIR}/payload.bin" || exit 1
    cat >"${TEST_DIR}/recv.py" <<'PY'
import socket
s = socket.socket()
s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
s.bind(("0.0.0.0", 18092))
s.listen(1)
c, _ = s.accept()
f = open("/tmp/ft_net_multi_11.bin", "wb")
while True:
    data = c.recv(65536)
    if not data:
        break
    f.write(data)
f.close()
c.close()
s.close()
PY
    payload_b64=$(base64 -w0 <"${TEST_DIR}/recv.py")
    P_SSH_CMD --node 2 --cmd "if systemctl is-active --quiet firewalld; then firewall-cmd --add-port=${PORT}/tcp >/dev/null 2>&1; fi; pkill -f '[f]t_net_multi_11_recv.py' >/dev/null 2>&1; echo ${payload_b64} | base64 -d >/tmp/ft_net_multi_11_recv.py; nohup python3 /tmp/ft_net_multi_11_recv.py >/tmp/ft_net_multi_11_recv.log 2>&1 & sleep 1; true" >/tmp/ft_net_multi_11.start 2>&1 ||
        { LOG_ERROR "Precondition failed: cannot start receiver on node2: $(tr '\n' ' ' </tmp/ft_net_multi_11.start)"; exit 1; }
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    local_sum=$(sha256sum "${TEST_DIR}/payload.bin" | awk '{print $1}')
    python3 -c "
import socket
data = open('${TEST_DIR}/payload.bin', 'rb').read()
s = socket.create_connection(('${NODE2_IPV4}', ${PORT}), 5)
s.sendall(data)
s.shutdown(socket.SHUT_WR)
s.close()
" >/tmp/ft_net_multi_11.send 2>&1
    send_rc=$?
    sleep 2
    P_SSH_CMD --node 2 --cmd "sha256sum ${REMOTE_FILE} | awk '{print \$1}'" >/tmp/ft_net_multi_11.sha 2>&1
    remote_sum=$(tail -n 1 /tmp/ft_net_multi_11.sha)
    LOG_INFO "send_rc=${send_rc} local_sha=${local_sum} remote_sha='${remote_sum}'"

    same=no
    [ -n "${local_sum}" ] && [ "${local_sum}" = "${remote_sum}" ] && same=yes
    assert_eq "send=${send_rc} checksum_match=${same}" \
        "send=0 checksum_match=yes" \
        "256 KiB sent from node1 to node2:${PORT} must arrive with the same sha256 (E06)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    P_SSH_CMD --node 2 --cmd "pkill -f '[f]t_net_multi_11_recv.py' >/dev/null 2>&1; if systemctl is-active --quiet firewalld; then firewall-cmd --remove-port=${PORT}/tcp >/dev/null 2>&1; fi; rm -f ${REMOTE_FILE} /tmp/ft_net_multi_11_recv.py /tmp/ft_net_multi_11_recv.log; true" >/dev/null 2>&1
    rm -rf "${TEST_DIR}" /tmp/ft_net_multi_11.start /tmp/ft_net_multi_11.send /tmp/ft_net_multi_11.sha
    LOG_INFO "End to restore the test environment."
}

main "$@"
