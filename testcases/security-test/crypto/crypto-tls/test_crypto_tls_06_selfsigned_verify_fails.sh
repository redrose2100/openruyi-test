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
# @Desc      :   Security test: a self-signed certificate is rejected by openssl verify
# @TC        :   TC-SEC-CT-06
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/crypto/crypto-tls/crypto_tls_lib.sh"

EXECUTE_T=120
TEST_DIR="/tmp/security_crypto_tls_06_selfsigned"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    tls_require_openssl
    tls_make_selfsigned "${TEST_DIR}/cert" localhost 2 || exit 1
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    verify_rc=0
    timeout 30 openssl verify "${TEST_DIR}/cert/cert.pem" \
        >"${TEST_DIR}/verify.out" 2>&1 || verify_rc=$?
    verify_out=$(tr '\n' ' ' <"${TEST_DIR}/verify.out")
    LOG_INFO "openssl verify 自签证书: rc=${verify_rc} 输出='${verify_out}'"

    result=1
    detail="未给出可判定的校验结论"
    if grep -qiE 'Could not open|Error loading file|Unable to load certificate' "${TEST_DIR}/verify.out"; then
        # 证书文件没读到 ≠ 自签被拒，必须区分开。
        detail="证书文件未能加载(rc=${verify_rc})"
    elif [ "${verify_rc}" -eq 0 ]; then
        detail="自签证书竟然通过校验(rc=0)"
    elif grep -qiE 'self[- ]signed|unable to get (local )?issuer|self signed certificate' "${TEST_DIR}/verify.out"; then
        result=0
        detail="被拒绝且原因指向自签/无签发者"
    else
        detail="被拒绝但原因不是自签(rc=${verify_rc})"
    fi

    echo "object=self-signed-cert expected=verify-failed actual-rc=${verify_rc} detail=${detail}" \
        >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "自签证书期望 verify 失败且报自签/无签发者, 实测 rc=${verify_rc}, 判定='${detail}', 输出='${verify_out}'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
