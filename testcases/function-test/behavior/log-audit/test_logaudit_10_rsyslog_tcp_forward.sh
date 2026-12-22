#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : log-audit G03: @@127.0.0.1:<port> delivers a log line over TCP
# @TC     : TC-FT-LOG-10

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/restore.sh"

EXECUTE_T=240
CONF=/etc/rsyslog.d/49-ft-log-10.conf
PORT=15140
TEST_DIR=/tmp/ft_log_10
TAG=ftlog10

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    command -v rsyslogd >/dev/null 2>&1 || DNF_INSTALL rsyslog
    require_cmd rsyslogd logger python3 systemctl
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    rm -f "${CONF}"
    cat >"${TEST_DIR}/listener.py" <<'PY'
import socket
import sys

s = socket.socket()
s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
s.bind(("127.0.0.1", 15140))
s.listen(1)
c, _ = s.accept()
c.settimeout(10)
data = b""
try:
    while True:
        chunk = c.recv(4096)
        if not chunk:
            break
        data += chunk
except OSError:
    pass
open(sys.argv[1], "wb").write(data)
c.close()
s.close()
PY
    python3 "${TEST_DIR}/listener.py" "${TEST_DIR}/received.log" >"${TEST_DIR}/listener.out" 2>&1 &
    LISTEN_PID=$!
    sleep 1
    cat >"${CONF}" <<'CONFEOF'
*.* @@127.0.0.1:15140
CONFEOF
    snapshot_service rsyslog
    systemctl restart rsyslog >/dev/null 2>&1
    systemctl is-active --quiet rsyslog || { LOG_ERROR "Precondition failed: rsyslog is not active after restart"; exit 1; }
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    marker="ft-log-10-$(date +%s)-$$"
    logger -t "${TAG}" "${marker}"
    found=0
    for _try in $(seq 1 15); do
        found=$(grep -acF -- "${marker}" "${TEST_DIR}/received.log" 2>/dev/null)
        [ "${found}" -ge 1 ] && break
        sleep 1
    done
    LOG_INFO "marker='${marker}' tcp_received=${found} listener_alive=$(kill -0 "${LISTEN_PID}" 2>/dev/null && printf yes || printf no)"

    assert_eq "tcp_received=${found}" \
        "tcp_received=1" \
        "rsyslog @@127.0.0.1:${PORT} must deliver ${marker} over TCP (G03)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    kill "${LISTEN_PID}" >/dev/null 2>&1
    rm -f "${CONF}"
    systemctl restart rsyslog >/dev/null 2>&1
    rm -rf "${TEST_DIR}"
    restore_service
    LOG_INFO "End to restore the test environment."
}

main "$@"
