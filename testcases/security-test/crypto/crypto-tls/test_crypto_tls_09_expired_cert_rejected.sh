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
# @Desc      :   Security test: an expired certificate is rejected with the expired reason
# @TC        :   TC-SEC-CT-09
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/crypto/crypto-tls/crypto_tls_lib.sh"

EXECUTE_T=120
TEST_DIR="/tmp/security_crypto_tls_09_expired"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    tls_require_openssl
    tls_make_ca "${TEST_DIR}/ca" || exit 1
    # 同一 CA 下签两张：一张有效期已经结束，一张正常，用来证明"报 expired"不是 CA 配错。
    tls_make_expired "${TEST_DIR}/expired" "${TEST_DIR}/ca" || exit 1
    tls_make_signed "${TEST_DIR}/fresh" localhost "${TEST_DIR}/ca" || exit 1
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    expired_rc=0
    timeout 30 openssl verify -CAfile "${TEST_DIR}/ca/ca.pem" "${TEST_DIR}/expired/cert.pem" \
        >"${TEST_DIR}/expired.out" 2>&1 || expired_rc=$?
    expired_out=$(tr '\n' ' ' <"${TEST_DIR}/expired.out")
    LOG_INFO "校验过期证书: rc=${expired_rc} 输出='${expired_out}'"

    fresh_rc=0
    timeout 30 openssl verify -CAfile "${TEST_DIR}/ca/ca.pem" "${TEST_DIR}/fresh/cert.pem" \
        >"${TEST_DIR}/fresh.out" 2>&1 || fresh_rc=$?
    fresh_out=$(tr '\n' ' ' <"${TEST_DIR}/fresh.out")
    LOG_INFO "校验同 CA 下的有效证书: rc=${fresh_rc} 输出='${fresh_out}'"

    # 两步合成一条判定：过期证书必须因 expired 被拒，且同 CA 的有效证书必须通过，
    # 后者排除"CAfile 本身不工作导致两张都失败"的假通过。
    result=1
    detail="两步结论不成立"
    if grep -qiE 'Could not open|Error loading file' "${TEST_DIR}/expired.out" "${TEST_DIR}/fresh.out"; then
        detail="证书或 CA 文件未能加载"
    elif [ "${fresh_rc}" -ne 0 ]; then
        detail="同 CA 的有效证书也未通过(rc=${fresh_rc}), CA 链路不工作"
    elif [ "${expired_rc}" -eq 0 ]; then
        detail="过期证书竟然通过校验(rc=0)"
    elif grep -qiE 'certificate has expired|error 10' "${TEST_DIR}/expired.out"; then
        result=0
        detail="过期证书被拒且原因为 expired"
    else
        detail="过期证书被拒但原因不是 expired(rc=${expired_rc})"
    fi

    echo "object=expired-cert expected=verify-failed-with-expired actual-rc=${expired_rc} fresh-rc=${fresh_rc} detail=${detail}" \
        >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "过期证书期望 verify 报 expired 而失败, 且同 CA 有效证书通过; 实测 expired rc=${expired_rc} fresh rc=${fresh_rc}, 判定='${detail}', expired 输出='${expired_out}', fresh 输出='${fresh_out}'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
