#!/usr/bin/bash

# Copyright (c) 2026. openRuyi contributors. ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.

# #############################################
# @Author    :   openruyi-autotest
# @Contact   :   openruyi@osssc.ac.cn
# @Date      :   2026-12-17
# @License   :   Mulan PSL v2
# @Desc      :   TLS trust chain, untrusted CA, expiry and hostname checks
# @TC        :   TC-TR-0013-01
# @Upstream  :   testcases/functional/security-auth/TC-TR-0013-01.md
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

TEST_DIR="/tmp/oe_test_security_auth_tls"
PORT_OK=4433
PORT_EXPIRED=4434

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    DNF_INSTALL "openssl"
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    cd "${TEST_DIR}" || exit 1
    # Every material step is judged: a half-built PKI would otherwise surface later as
    # "TLS materials invalid" with no hint which openssl command failed.
    openssl req -x509 -newkey rsa:2048 -nodes -keyout ca1.key -out ca1.crt -days 30 \
        -subj "/CN=ruyi-test-ca1" >ca1.log 2>&1 || {
        LOG_ERROR "cannot create ca1: $(tail -n 3 ca1.log)"; exit 1; }
    openssl req -x509 -newkey rsa:2048 -nodes -keyout ca2.key -out ca2.crt -days 30 \
        -subj "/CN=ruyi-test-ca2" >ca2.log 2>&1 || {
        LOG_ERROR "cannot create ca2: $(tail -n 3 ca2.log)"; exit 1; }
    openssl req -newkey rsa:2048 -nodes -keyout server.key -out server.csr \
        -subj "/CN=localhost" >server.log 2>&1 || {
        LOG_ERROR "cannot create the server key/csr: $(tail -n 3 server.log)"; exit 1; }
    openssl x509 -req -in server.csr -CA ca1.crt -CAkey ca1.key -CAcreateserial \
        -out server.crt -days 30 -sha256 >sign.log 2>&1 || {
        LOG_ERROR "cannot sign server.crt: $(tail -n 3 sign.log)"; exit 1; }
    cat >ca.cnf <<'EOF'
[ca]
default_ca = CA_default
[CA_default]
dir = .
database = index.txt
new_certs_dir = .
certificate = ca1.crt
private_key = ca1.key
serial = ca1.srl
default_md = sha256
policy = policy_any
[policy_any]
commonName = supplied
EOF
    : >index.txt
    echo 1000 >ca1.srl
    openssl ca -batch -config ca.cnf -in server.csr -out expired.crt \
        -startdate 20200101000000Z -enddate 20200102000000Z >expired.log 2>&1 || {
        LOG_ERROR "cannot create the expired certificate: $(tail -n 3 expired.log)"; exit 1; }
    openssl s_server -accept "${PORT_OK}" -cert server.crt -key server.key -www -quiet \
        >s_server_ok.log 2>&1 &
    echo $! >s_server_ok.pid
    openssl s_server -accept "${PORT_EXPIRED}" -cert expired.crt -key server.key -www -quiet \
        >s_server_expired.log 2>&1 &
    echo $! >s_server_expired.pid
    # Wait for the ports instead of a fixed sleep: a slow start used to turn into
    # "endpoints are not listening" with no distinction from a crashed s_server.
    for _ in 1 2 3 4 5 6 7 8 9 10; do
        ss -ltn >listen-wait.log 2>&1
        grep -q ":${PORT_OK} " listen-wait.log && grep -q ":${PORT_EXPIRED} " listen-wait.log && break
        sleep 1
    done
    if ! kill -0 "$(cat s_server_ok.pid)" 2>/dev/null || ! kill -0 "$(cat s_server_expired.pid)" 2>/dev/null; then
        LOG_ERROR "openssl s_server exited early: ok=$(tail -n 3 s_server_ok.log | tr '\n' ' ') expired=$(tail -n 3 s_server_expired.log | tr '\n' ' ')"
        exit 1
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."
    cd "${TEST_DIR}" || exit 1

    # Expected result 1: server.crt verifies against ca1, ca2 is a different trust
    # anchor, and the "expired" certificate really is in the past. All three are
    # properties of the material the run then relies on.
    openssl verify -CAfile ca1.crt server.crt >verify.log 2>&1
    verify_rc=$?
    openssl verify -CAfile ca2.crt server.crt >verify-ca2.log 2>&1
    verify_ca2_rc=$?
    expired_end=$(openssl x509 -in expired.crt -noout -enddate | cut -d= -f2)
    expired_end_ts=$(date -d "${expired_end}" +%s 2>/dev/null)
    test "${verify_rc}" -eq 0 && test "${verify_ca2_rc}" -ne 0 &&
        test -n "${expired_end_ts}" && test "${expired_end_ts}" -lt "$(date +%s)"
    CHECK_RESULT $? 0 0 "TLS materials invalid: verify_ca1=${verify_rc} verify_ca2=${verify_ca2_rc} expired_end='${expired_end}': $(cat verify.log)"

    # Expected result 2: both TLS endpoints are listening.
    # Both listening sockets must belong to this run's s_server processes.
    ss -ltnp >"${TEST_DIR}/listen.log" 2>&1
    ok_pid=$(cat s_server_ok.pid)
    exp_pid=$(cat s_server_expired.pid)
    grep -q ":${PORT_OK} .*pid=${ok_pid}" "${TEST_DIR}/listen.log" &&
        grep -q ":${PORT_EXPIRED} .*pid=${exp_pid}" "${TEST_DIR}/listen.log"
    CHECK_RESULT $? 0 0 "TLS endpoints are not listening with the expected pids (${ok_pid}/${exp_pid}): $(cat "${TEST_DIR}/listen.log")"

    # Expected result 3: a valid chain verifies with return code 0.
    openssl s_client -connect 127.0.0.1:"${PORT_OK}" -CAfile ca1.crt </dev/null >s_client-ok.log 2>&1
    valid_rc=$?
    LOG_INFO "valid chain: $(grep 'Verify return code' s_client-ok.log | head -n 1)"
    test "${valid_rc}" -eq 0
    CHECK_RESULT $? 0 0 "valid chain verification failed, rc=${valid_rc}: $(grep 'Verify return code' s_client-ok.log)"

    # Expected result 4: an untrusted CA is rejected.
    openssl s_client -verify_return_error -connect 127.0.0.1:"${PORT_OK}" -CAfile ca2.crt </dev/null \
        >s_client-untrusted.log 2>&1
    untrusted_rc=$?
    LOG_INFO "untrusted CA: $(grep -iE 'unable to get local issuer|self-signed|verify error' s_client-untrusted.log | head -n 1)"
    test "${untrusted_rc}" -ne 0
    CHECK_RESULT $? 0 0 "untrusted CA was not rejected, rc=${untrusted_rc}: $(grep -iE 'verify|error' s_client-untrusted.log | tail -n 3)"

    # Expected result 5: the expired certificate is rejected.
    openssl s_client -verify_return_error -connect 127.0.0.1:"${PORT_EXPIRED}" -CAfile ca1.crt </dev/null \
        >s_client-expired.log 2>&1
    expired_rc=$?
    LOG_INFO "expired certificate: $(grep -iE 'certificate has expired|expired' s_client-expired.log | head -n 1)"
    test "${expired_rc}" -ne 0
    CHECK_RESULT $? 0 0 "expired certificate was not rejected, rc=${expired_rc}: $(grep -iE 'expire|error' s_client-expired.log | tail -n 3)"

    # Expected result 6: a hostname mismatch is rejected.
    openssl s_client -verify_return_error -connect 127.0.0.1:"${PORT_OK}" -CAfile ca1.crt \
        -verify_hostname example.com </dev/null >s_client-hostname.log 2>&1
    hostname_rc=$?
    LOG_INFO "hostname mismatch: $(grep -iE 'hostname mismatch|does not match' s_client-hostname.log | head -n 1)"
    test "${hostname_rc}" -ne 0
    CHECK_RESULT $? 0 0 "hostname mismatch was not rejected, rc=${hostname_rc}: $(grep -iE 'hostname|verify' s_client-hostname.log | tail -n 3)"

    # Expected result 7: with -verify_return_error only the rejection cases fail; without it all return 0.
    openssl s_client -connect 127.0.0.1:"${PORT_OK}" -CAfile ca2.crt </dev/null >s_client-untrusted-plain.log 2>&1
    plain_untrusted_rc=$?
    openssl s_client -connect 127.0.0.1:"${PORT_EXPIRED}" -CAfile ca1.crt </dev/null >s_client-expired-plain.log 2>&1
    plain_expired_rc=$?
    openssl s_client -connect 127.0.0.1:"${PORT_OK}" -CAfile ca1.crt -verify_hostname example.com \
        </dev/null >s_client-hostname-plain.log 2>&1
    plain_hostname_rc=$?
    test "${valid_rc}" -eq 0 && test "${untrusted_rc}" -ne 0 && test "${expired_rc}" -ne 0 && test "${hostname_rc}" -ne 0 &&
        test "${plain_untrusted_rc}" -eq 0 && test "${plain_expired_rc}" -eq 0 && test "${plain_hostname_rc}" -eq 0
    CHECK_RESULT $? 0 0 "verify_return_error behaviour mismatch: plain=${plain_untrusted_rc}/${plain_expired_rc}/${plain_hostname_rc} strict=${untrusted_rc}/${expired_rc}/${hostname_rc}"

    # Expected result 8: endpoints are terminated, directory removed and ports closed.
    ok_pid=$(cat s_server_ok.pid)
    exp_pid=$(cat s_server_expired.pid)
    kill "${ok_pid}" "${exp_pid}" 2>/dev/null
    sleep 2
    ss -ltnp >after-kill.log 2>&1
    # Judge the pids that were serving, not just "the port is free": another process
    # could have taken the port, and a killed pid must disappear.
    ! kill -0 "${ok_pid}" 2>/dev/null && ! kill -0 "${exp_pid}" 2>/dev/null &&
        ! grep -q ":${PORT_OK} .*pid=${ok_pid}" after-kill.log &&
        ! grep -q ":${PORT_EXPIRED} .*pid=${exp_pid}" after-kill.log
    ports_rc=$?
    cd /tmp || exit 1
    rm -rf "${TEST_DIR}"
    test "${ports_rc}" -eq 0 && test ! -e "${TEST_DIR}"
    CHECK_RESULT $? 0 0 "TLS endpoints or test directory were not cleaned up"
    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    if [ -f "${TEST_DIR}/s_server_ok.pid" ]; then
        kill "$(cat "${TEST_DIR}/s_server_ok.pid")" >/dev/null 2>&1
    fi
    if [ -f "${TEST_DIR}/s_server_expired.pid" ]; then
        kill "$(cat "${TEST_DIR}/s_server_expired.pid")" >/dev/null 2>&1
    fi
    sleep 1
    rm -rf "${TEST_DIR}"
    DNF_REMOVE 1
    LOG_INFO "End to restore the test environment."
}

main "$@"
