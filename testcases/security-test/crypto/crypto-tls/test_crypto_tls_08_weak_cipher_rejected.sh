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
# @Desc      :   Security test: weak ciphers (RC4 / 3DES) cannot be negotiated
# @TC        :   TC-SEC-CT-08
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/crypto/crypto-tls/crypto_tls_lib.sh"

EXECUTE_T=120
TEST_DIR="/tmp/security_crypto_tls_08_weak_cipher"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    tls_require_openssl
    tls_make_selfsigned "${TEST_DIR}/cert" localhost 2 || exit 1
    tls_start_server "${TEST_DIR}/cert/cert.pem" "${TEST_DIR}/cert/key.pem" \
        "${TEST_DIR}/s_server.log" || exit 1
    # 正向对照：服务器活着且默认策略能协商 TLS1.2；弱算法用例必须排除"端口没开"。
    tls_control_handshake "${TEST_DIR}/control.out"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    result=0
    detail=""
    # 两个候选弱算法逐个试，任一能协商成功即判红；都被拒才通过。
    for cipher in RC4-SHA DES-CBC3-SHA; do
        handshake_rc=0
        tls_handshake "${TLS_PORT}" "${TEST_DIR}/${cipher}.out" "-tls1_2" "-cipher" "${cipher}" || handshake_rc=$?
        tls_judge_rejection "${handshake_rc}" "${TEST_DIR}/${cipher}.out"
        LOG_INFO "弱算法 ${cipher}: rc=${handshake_rc} 判定=${TLS_REJECT_DETAIL}"
        if [ "${TLS_REJECT_RESULT}" -ne 0 ]; then
            result=1
            detail="${detail}${cipher}: rc=${handshake_rc} ${TLS_REJECT_DETAIL}; "
        else
            detail="${detail}${cipher}: ${TLS_REJECT_DETAIL}; "
        fi
        if [ "${handshake_rc}" -eq 0 ]; then
            detail="${detail}${cipher} 握手成功(rc=0); "
            result=1
        fi
    done

    echo "object=weak-ciphers(RC4-SHA,DES-CBC3-SHA) expected=rejected actual='${detail}'" \
        >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "弱算法期望全部协商失败, 实测 '${detail}', RC4 输出: $(tr '\n' ' ' <"${TEST_DIR}/RC4-SHA.out" 2>/dev/null | head -c 400), 3DES 输出: $(tr '\n' ' ' <"${TEST_DIR}/DES-CBC3-SHA.out" 2>/dev/null | head -c 400)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    tls_stop_server
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
