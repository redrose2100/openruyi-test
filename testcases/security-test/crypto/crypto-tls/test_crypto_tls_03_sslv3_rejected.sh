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
# @Desc      :   Security test: SSLv3 cannot be negotiated; a build without SSLv3 counts as pass with a note
# @TC        :   TC-SEC-CT-03
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/crypto/crypto-tls/crypto_tls_lib.sh"

EXECUTE_T=120
TEST_DIR="/tmp/security_crypto_tls_03_sslv3"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    tls_require_openssl
    tls_make_selfsigned "${TEST_DIR}/cert" localhost 2 || exit 1
    tls_start_server "${TEST_DIR}/cert/cert.pem" "${TEST_DIR}/cert/key.pem" \
        "${TEST_DIR}/s_server.log" || exit 1
    # 正向对照：端口有人听且默认策略能协商 TLS1.2，否则"握手失败"可能是端口没开。
    tls_control_handshake "${TEST_DIR}/control.out"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    # OpenSSL 3 已经彻底删掉 SSLv3（-ssl3 参数不存在，建库时也没有该协议）。
    # 这时用 -min_protocol/-max_protocol SSLv3 表达同一个意图：如果连"只谈 SSLv3"
    # 都建立不了会话，结论是编译期已禁用该协议——按 spec 仍算通过，但口径要写明。
    vopt=$(tls_client_flag "-ssl3")
    if [ -n "${vopt}" ]; then
        LOG_INFO "客户端参数 '-ssl3' 可用, 直接发起 SSLv3 协商"
        handshake_rc=0
        tls_handshake "${TLS_PORT}" "${TEST_DIR}/client.out" "-ssl3" || handshake_rc=$?
        tls_judge_rejection "${handshake_rc}" "${TEST_DIR}/client.out"
    else
        LOG_WARN "客户端已无 -ssl3 参数（OpenSSL 3 移除）, 改用 -min_protocol/-max_protocol SSLv3 表达同一意图"
        handshake_rc=0
        tls_handshake "${TLS_PORT}" "${TEST_DIR}/client.out" \
            "-min_protocol" "SSLv3" "-max_protocol" "SSLv3" || handshake_rc=$?
        tls_judge_rejection "${handshake_rc}" "${TEST_DIR}/client.out"
        if [ "${TLS_REJECT_RESULT}" -eq 0 ]; then
            TLS_REJECT_DETAIL="编译期禁用: 客户端已无 SSLv3 支持(无 -ssl3 且 SSLv3 握手不可发起), ${TLS_REJECT_DETAIL}"
        fi
    fi
    echo "object=SSLv3 expected=handshake-rejected actual-rc=${handshake_rc} detail=${TLS_REJECT_DETAIL}" \
        >"${TEST_DIR}/evidence.log"
    LOG_INFO "SSLv3 握手: rc=${handshake_rc} 判定=${TLS_REJECT_DETAIL}"
    CHECK_RESULT "${TLS_REJECT_RESULT}" 0 0 "SSLv3 期望握手失败, 实测 rc=${handshake_rc}, 判定='${TLS_REJECT_DETAIL}', 输出: $(tr '\n' ' ' <"${TEST_DIR}/client.out" 2>/dev/null | head -c 600)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    tls_stop_server
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
