#!/usr/bin/bash

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : log-audit G03: @127.0.0.1:<port> delivers a log line over UDP
# @TC     : TC-FT-LOG-11

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/restore.sh"

EXECUTE_T=240
CONF=/etc/rsyslog.d/49-ft-log-11.conf
PORT=15141
TEST_DIR=/tmp/ft_log_11
TAG=ftlog11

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
import time

s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
s.bind(("127.0.0.1", 15141))
s.settimeout(15)
data = b""
end = time.time() + 15
while time.time() < end:
    try:
        chunk, _ = s.recvfrom(65535)
        data += chunk
    except OSError:
        break
open(sys.argv[1], "wb").write(data)
PY
    python3 "${TEST_DIR}/listener.py" "${TEST_DIR}/received.log" >"${TEST_DIR}/listener.out" 2>&1 &
    LISTEN_PID=$!
    sleep 1
    cat >"${CONF}" <<'CONFEOF'
*.* @127.0.0.1:15141
CONFEOF
    snapshot_service rsyslog
    systemctl restart rsyslog >/dev/null 2>&1
    systemctl is-active --quiet rsyslog || { LOG_ERROR "Precondition failed: rsyslog is not active after restart"; exit 1; }
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    marker="ft-log-11-$(date +%s)-$$"
    logger -t "${TAG}" "${marker}"
    found=0
    for _try in $(seq 1 15); do
        found=$(grep -acF -- "${marker}" "${TEST_DIR}/received.log" 2>/dev/null)
        [ "${found}" -ge 1 ] && break
        sleep 1
    done
    LOG_INFO "marker='${marker}' udp_received=${found}"

    assert_eq "udp_received=${found}" \
        "udp_received=1" \
        "rsyslog @127.0.0.1:${PORT} must deliver ${marker} over UDP (G03)"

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
