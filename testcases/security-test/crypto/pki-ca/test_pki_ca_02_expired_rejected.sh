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
# @Desc      :   Security test: an already expired certificate is rejected with the expired reason
# @TC        :   TC-SEC-PKI-02
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/crypto/pki-ca/pki_ca_lib.sh"

EXECUTE_T=120
TEST_DIR="/tmp/security_pki_ca_02_expired"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 30 rm -rf "${TEST_DIR}"
    timeout 30 mkdir -p "${TEST_DIR}"
    pki_require_openssl
    pki_make_root_ca "${TEST_DIR}/ca" || exit 1
    # 同一 CA 下签两张：一张有效期已结束（2020-01-01 ~ 2020-02-01），一张正常。
    # 有效期结束用 `openssl ca -startdate/-enddate` 构造——`req -x509 -days -1` 在
    # OpenSSL 3 会被拒（Non-positive number "-1"），不能用。
    pki_make_csr "${TEST_DIR}/expired" localhost || exit 1
    pki_ca_sign "${TEST_DIR}/expired" "${TEST_DIR}/ca" leaf_ext \
        20200101000000Z 20200201000000Z || exit 1
    pki_make_csr "${TEST_DIR}/fresh" localhost || exit 1
    pki_ca_sign "${TEST_DIR}/fresh" "${TEST_DIR}/ca" leaf_ext || exit 1
    LOG_INFO "过期证书与同 CA 有效证书已在 ${TEST_DIR} 现场生成"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    expired_rc=0
    timeout 60 openssl verify -CAfile "${TEST_DIR}/ca/ca.pem" "${TEST_DIR}/expired/cert.pem" \
        >"${TEST_DIR}/expired.out" 2>&1 || expired_rc=$?
    expired_out=$(tr '\n' ' ' <"${TEST_DIR}/expired.out")
    LOG_INFO "校验过期证书: rc=${expired_rc} 输出='${expired_out}'"

    fresh_rc=0
    timeout 60 openssl verify -CAfile "${TEST_DIR}/ca/ca.pem" "${TEST_DIR}/fresh/cert.pem" \
        >"${TEST_DIR}/fresh.out" 2>&1 || fresh_rc=$?
    fresh_out=$(tr '\n' ' ' <"${TEST_DIR}/fresh.out")
    LOG_INFO "校验同 CA 下的有效证书: rc=${fresh_rc} 输出='${fresh_out}'"

    # 一条判定里两步都用 openssl verify：先证"同一个 CAfile 能验通有效证书"（对照组），
    # 再判"过期证书必须被拒且原因是 expired"。没有对照组时，CAfile 读失败也会让
    # 过期证书"被拒"，那是假通过。两步合成一条 CHECK_RESULT，避免一例多条判定。
    result=1
    detail="两步结论不成立"
    if grep -qiE 'Could not open|Error loading file|Unable to load' "${TEST_DIR}/expired.out" "${TEST_DIR}/fresh.out"; then
        detail="证书或 CA 文件未能加载"
    elif [ "${fresh_rc}" -ne 0 ]; then
        detail="同 CA 的有效证书也未通过 (rc=${fresh_rc}), CA 链路不工作"
    elif [ "${expired_rc}" -eq 0 ]; then
        detail="过期证书竟然通过校验 (rc=0)"
    elif grep -qiE 'certificate has expired|error 10' "${TEST_DIR}/expired.out"; then
        result=0
        detail="过期证书被拒且原因为 expired"
    else
        detail="过期证书被拒但原因不是 expired (rc=${expired_rc})"
    fi

    echo "object=expired-cert expected=rejected-with-expired actual-expired-rc=${expired_rc} actual-fresh-rc=${fresh_rc} detail=${detail}" \
        >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "期望过期证书被 verify 以 expired 原因拒绝, 且同 CA 有效证书通过; 实测 expired rc=${expired_rc} fresh rc=${fresh_rc}, 判定='${detail}', expired 输出='${expired_out}', fresh 输出='${fresh_out}'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 30 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
