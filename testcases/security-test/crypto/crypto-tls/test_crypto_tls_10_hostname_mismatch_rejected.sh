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
# @Desc      :   Security test: hostname verification rejects a certificate issued for another name
# @TC        :   TC-SEC-CT-10
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/crypto/crypto-tls/crypto_tls_lib.sh"

EXECUTE_T=120
TEST_DIR="/tmp/security_crypto_tls_10_hostname"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    tls_require_openssl
    tls_make_ca "${TEST_DIR}/ca" || exit 1
    # 证书只签给 CN=localhost（SAN 也只有 localhost），用来验证主机名校验确实生效。
    tls_make_signed "${TEST_DIR}/leaf" localhost "${TEST_DIR}/ca" || exit 1
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    match_rc=0
    timeout 30 openssl verify -CAfile "${TEST_DIR}/ca/ca.pem" -verify_hostname localhost \
        "${TEST_DIR}/leaf/cert.pem" >"${TEST_DIR}/match.out" 2>&1 || match_rc=$?
    match_out=$(tr '\n' ' ' <"${TEST_DIR}/match.out")
    LOG_INFO "按 localhost 校验: rc=${match_rc} 输出='${match_out}'"

    mismatch_rc=0
    timeout 30 openssl verify -CAfile "${TEST_DIR}/ca/ca.pem" -verify_hostname other.example \
        "${TEST_DIR}/leaf/cert.pem" >"${TEST_DIR}/mismatch.out" 2>&1 || mismatch_rc=$?
    mismatch_out=$(tr '\n' ' ' <"${TEST_DIR}/mismatch.out")
    LOG_INFO "按 other.example 校验: rc=${mismatch_rc} 输出='${mismatch_out}'"

    # 两步合成一条判定：同名必须通过（证明链本身可用），异名必须失败且原因指向
    # 主机名不匹配（error 62 / hostname mismatch），后者排除"证书链本身就坏"的假通过。
    result=1
    detail="两步结论不成立"
    if grep -qiE 'Could not open|Error loading file' "${TEST_DIR}/match.out" "${TEST_DIR}/mismatch.out"; then
        detail="证书或 CA 文件未能加载"
    elif [ "${match_rc}" -ne 0 ]; then
        detail="同名校验未通过(rc=${match_rc}), 证书链本身不可用"
    elif [ "${mismatch_rc}" -eq 0 ]; then
        detail="异名校验竟然通过(rc=0), 主机名校验未生效"
    elif grep -qiE 'hostname mismatch|error 62|does not match' "${TEST_DIR}/mismatch.out"; then
        result=0
        detail="异名被拒且原因为主机名不匹配"
    else
        detail="异名被拒但原因不是主机名不匹配(rc=${mismatch_rc})"
    fi

    echo "object=hostname-check(CN=localhost) expected=mismatch-rejected actual-match-rc=${match_rc} actual-mismatch-rc=${mismatch_rc} detail=${detail}" \
        >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "主机名校验期望: localhost 通过 + other.example 因不匹配失败; 实测 match rc=${match_rc} mismatch rc=${mismatch_rc}, 判定='${detail}', match 输出='${match_out}', mismatch 输出='${mismatch_out}'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
