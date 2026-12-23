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
# @Desc      :   Security test: TLS 1.0 cannot be negotiated against the distro default policy
# @TC        :   TC-SEC-CT-01
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/crypto/crypto-tls/crypto_tls_lib.sh"

EXECUTE_T=120
TEST_DIR="/tmp/security_crypto_tls_01_tls10"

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

    # OpenSSL 3.5 起 -tls1_0 被删除、只留 -tls1；两者都表示"只谈 TLS1.0"。
    vopt=$(tls_client_flag "-tls1_0")
    if [ -z "${vopt}" ]; then
        vopt=$(tls_client_flag "-tls1")
    fi
    if [ -z "${vopt}" ]; then
        # 连"只谈 TLS1.0"都没法表达：协议在客户端就不存在，属于更强的结论，
        # 但仍要把口径写清楚，不能让它看起来像"服务端拒绝"。
        TLS_REJECT_RESULT=1
        TLS_REJECT_DETAIL="客户端无任何可指定 TLS1.0 的参数，未真正发起协商"
        handshake_rc=127
    else
        LOG_INFO "使用客户端参数 '${vopt}' 发起 TLS1.0 协商"
        handshake_rc=0
        tls_handshake "${TLS_PORT}" "${TEST_DIR}/client.out" "${vopt}" || handshake_rc=$?
        tls_judge_rejection "${handshake_rc}" "${TEST_DIR}/client.out"
    fi
    echo "object=TLSv1.0 expected=handshake-rejected actual-rc=${handshake_rc} detail=${TLS_REJECT_DETAIL}" \
        >"${TEST_DIR}/evidence.log"
    LOG_INFO "TLS1.0 握手: rc=${handshake_rc} 判定=${TLS_REJECT_DETAIL}"
    CHECK_RESULT "${TLS_REJECT_RESULT}" 0 0 "TLS1.0 期望握手失败, 实测 rc=${handshake_rc}, 判定='${TLS_REJECT_DETAIL}', 输出: $(tr '\n' ' ' <"${TEST_DIR}/client.out" | head -c 600)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    tls_stop_server
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
