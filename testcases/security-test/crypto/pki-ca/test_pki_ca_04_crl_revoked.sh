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
# @Desc      :   Security test: a revoked certificate is rejected under -crl_check while an unrevoked one still passes
# @TC        :   TC-SEC-PKI-04
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/crypto/pki-ca/pki_ca_lib.sh"

EXECUTE_T=120
TEST_DIR="/tmp/security_pki_ca_04_crl_revoked"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 30 rm -rf "${TEST_DIR}"
    timeout 30 mkdir -p "${TEST_DIR}"
    pki_require_openssl
    pki_make_root_ca "${TEST_DIR}/ca" || exit 1
    # 同一 CA 签两张叶子：revoked 进 CRL，kept 不进 CRL 作对照组。
    pki_make_csr "${TEST_DIR}/revoked" revoked.localhost || exit 1
    pki_ca_sign "${TEST_DIR}/revoked" "${TEST_DIR}/ca" leaf_ext || exit 1
    pki_make_csr "${TEST_DIR}/kept" kept.localhost || exit 1
    pki_ca_sign "${TEST_DIR}/kept" "${TEST_DIR}/ca" leaf_ext || exit 1
    pki_revoke "${TEST_DIR}/ca" "${TEST_DIR}/revoked/cert.pem" || exit 1
    pki_gencrl "${TEST_DIR}/ca" || exit 1
    LOG_INFO "CRL 已生成: ${TEST_DIR}/ca/crl.pem, index.txt 内容: $(tr '\n' '|' <"${TEST_DIR}/ca/index.txt" | head -c 400)"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    # CRL 本身必须可解析且确实包含一条吊销记录（"空 CRL"也能让 verify 失败于别的
    # 原因，比如 CRL 签名不对；先证明 CRL 是有效产物）。
    timeout 60 openssl crl -in "${TEST_DIR}/ca/crl.pem" -noout -text >"${TEST_DIR}/crl.txt" 2>&1
    crl_rc=$?
    crl_entries=$(grep -c 'Serial Number:' "${TEST_DIR}/crl.txt" 2>/dev/null || true)
    LOG_INFO "CRL 解析 rc=${crl_rc}, 吊销条目数=${crl_entries}"

    revoked_rc=0
    timeout 60 openssl verify -crl_check -CRLfile "${TEST_DIR}/ca/crl.pem" \
        -CAfile "${TEST_DIR}/ca/ca.pem" "${TEST_DIR}/revoked/cert.pem" \
        >"${TEST_DIR}/revoked.out" 2>&1 || revoked_rc=$?
    revoked_out=$(tr '\n' ' ' <"${TEST_DIR}/revoked.out")
    LOG_INFO "已吊销证书校验: rc=${revoked_rc} 输出='${revoked_out}'"

    kept_rc=0
    timeout 60 openssl verify -crl_check -CRLfile "${TEST_DIR}/ca/crl.pem" \
        -CAfile "${TEST_DIR}/ca/ca.pem" "${TEST_DIR}/kept/cert.pem" \
        >"${TEST_DIR}/kept.out" 2>&1 || kept_rc=$?
    kept_out=$(tr '\n' ' ' <"${TEST_DIR}/kept.out")
    LOG_INFO "未吊销证书校验: rc=${kept_rc} 输出='${kept_out}'"

    # 一条判定里三步都用 openssl：先证 CRL 是有效产物（可解析且含 1 条吊销记录），
    # 再证未吊销证书在 -crl_check 下仍通过（对照组），最后判已吊销证书必须报 revoked。
    # 缺了对照组，"所有证书都被拒"也会让反例"通过"。三步合成一条 CHECK_RESULT。
    result=1
    detail="结论不成立"
    if [ "${crl_rc}" -ne 0 ] || [ "${crl_entries}" -lt 1 ]; then
        detail="CRL 不可解析或不含吊销条目 (rc=${crl_rc}, entries=${crl_entries})"
    elif [ "${kept_rc}" -ne 0 ]; then
        detail="未吊销证书在 -crl_check 下未通过 (rc=${kept_rc}), 链或 CRL 配置有问题"
    elif [ "${revoked_rc}" -eq 0 ]; then
        detail="已吊销证书竟然通过 -crl_check 校验 (rc=0)"
    elif grep -qiE 'certificate revoked|error 23' "${TEST_DIR}/revoked.out"; then
        result=0
        detail="已吊销证书被拒，原因为 certificate revoked"
    else
        detail="已吊销证书被拒但原因不是 revoked (rc=${revoked_rc})"
    fi

    echo "object=revoked-cert expected=rejected-with-revoked actual-revoked-rc=${revoked_rc} actual-kept-rc=${kept_rc} crl-entries=${crl_entries} detail=${detail}" \
        >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "期望 CRL 有效且已吊销证书在 -crl_check 下报 revoked, 未吊销证书仍通过; 实测 CRL rc=${crl_rc} 条目=${crl_entries}, revoked rc=${revoked_rc} kept rc=${kept_rc}, 判定='${detail}', revoked 输出='${revoked_out}', kept 输出='${kept_out}'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 30 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
