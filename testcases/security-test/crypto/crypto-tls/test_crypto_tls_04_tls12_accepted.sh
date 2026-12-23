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
# @Date      :   2026-12-23
# @License   :   Mulan PSL v2
# @Desc      :   Security test: TLS 1.2 is negotiable (distro default policy still allows it)
# @TC        :   TC-SEC-CT-04
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/crypto/crypto-tls/crypto_tls_lib.sh"

EXECUTE_T=120
TEST_DIR="/tmp/security_crypto_tls_04_tls12"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    tls_require_openssl
    tls_make_selfsigned "${TEST_DIR}/cert" localhost 2 || exit 1
    tls_start_server "${TEST_DIR}/cert/cert.pem" "${TEST_DIR}/cert/key.pem" \
        "${TEST_DIR}/s_server.log" || exit 1
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    vopt=$(tls_client_flag "-tls1_2")
    if [ -z "${vopt}" ]; then
        result=1
        detail="客户端无 -tls1_2 参数，无法发起 TLS1.2 协商"
        proto=""
        handshake_rc=127
    else
        handshake_rc=0
        tls_handshake "${TLS_PORT}" "${TEST_DIR}/client.out" "-tls1_2" || handshake_rc=$?
        # 只看 rc 不够：rc=0 也可能是别的版本协商成的。取会话摘要里的 Protocol 行。
        proto=$(grep -aoE 'Protocol[[:space:]]*:[[:space:]]*[A-Za-z0-9.]+' "${TEST_DIR}/client.out" |
            tail -n 1 | awk '{print $NF}')
        result=1
        detail="未协商出 TLSv1.2"
        if [ "${handshake_rc}" -ne 0 ]; then
            detail="握手失败(rc=${handshake_rc})"
        elif [ "${proto}" = "TLSv1.2" ]; then
            result=0
            detail="协商成功且版本为 TLSv1.2"
        fi
    fi
    echo "object=TLSv1.2 expected=negotiated actual-rc=${handshake_rc} protocol='${proto}'" \
        >"${TEST_DIR}/evidence.log"
    LOG_INFO "TLS1.2 握手: rc=${handshake_rc} protocol='${proto}' 判定=${detail}"
    CHECK_RESULT "${result}" 0 0 "TLS1.2 期望可协商, 实测 rc=${handshake_rc} protocol='${proto}', 判定='${detail}', 输出: $(tr '\n' ' ' <"${TEST_DIR}/client.out" 2>/dev/null | head -c 600)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    tls_stop_server
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
