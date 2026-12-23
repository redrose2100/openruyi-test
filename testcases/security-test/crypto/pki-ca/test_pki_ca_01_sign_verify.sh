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
# @Desc      :   Security test: a locally built CA issues a leaf certificate that openssl verify accepts
# @TC        :   TC-SEC-PKI-01
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/crypto/pki-ca/pki_ca_lib.sh"

EXECUTE_T=120
TEST_DIR="/tmp/security_pki_ca_01_sign_verify"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 30 rm -rf "${TEST_DIR}"
    timeout 30 mkdir -p "${TEST_DIR}"
    pki_require_openssl
    pki_make_root_ca "${TEST_DIR}/ca" || exit 1
    pki_make_csr "${TEST_DIR}/leaf" localhost || exit 1
    pki_ca_sign "${TEST_DIR}/leaf" "${TEST_DIR}/ca" leaf_ext || exit 1
    LOG_INFO "CA 与叶子证书已在 ${TEST_DIR} 现场生成（不写系统信任库）"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    timeout 60 openssl x509 -in "${TEST_DIR}/leaf/cert.pem" -noout -text >"${TEST_DIR}/leaf.txt" 2>&1
    leaf_rc=$?
    LOG_INFO "叶子证书 basicConstraints: $(grep -A1 'Basic Constraints' "${TEST_DIR}/leaf.txt" | tr '\n' ' ')"

    verify_rc=0
    timeout 60 openssl verify -CAfile "${TEST_DIR}/ca/ca.pem" "${TEST_DIR}/leaf/cert.pem" \
        >"${TEST_DIR}/verify.out" 2>&1 || verify_rc=$?
    verify_out=$(tr '\n' ' ' <"${TEST_DIR}/verify.out")
    LOG_INFO "openssl verify rc=${verify_rc} 输出='${verify_out}'"

    # 判定：verify 必须返回 0，且输出里带 ": OK"；同时叶子证书必须是 CA:FALSE
    # （CA 签出来的如果是 CA:TRUE，这条"签发链路正常"的证据就不成立，会掩盖 CA 配置错误）。
    result=1
    detail=""
    if [ "${leaf_rc}" -ne 0 ]; then
        detail="叶子证书不可解析 (openssl x509 rc=${leaf_rc})"
    elif ! grep -q 'CA:FALSE' "${TEST_DIR}/leaf.txt"; then
        detail="叶子证书不是 CA:FALSE，签发扩展未生效"
    elif [ "${verify_rc}" -ne 0 ]; then
        detail="verify 失败 (rc=${verify_rc})"
    elif ! grep -q ': OK$' "${TEST_DIR}/verify.out"; then
        detail="verify 返回 0 但没有 ': OK' 结论行"
    else
        result=0
        detail="自建 CA 签发的叶子证书 verify 通过"
    fi

    echo "object=self-ca-signed-leaf expected=verify-ok actual-rc=${verify_rc} detail=${detail}" \
        >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "期望自建 CA 签发的叶子证书 openssl verify 通过 (rc=0 且输出含 ': OK'), 实测 rc=${verify_rc}, 判定='${detail}', 输出='${verify_out}'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 30 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
