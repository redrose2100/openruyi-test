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
# @Desc      :   Security test: an intermediate certificate without basicConstraints CA:TRUE cannot sign a trusted leaf
# @TC        :   TC-SEC-PKI-03
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/crypto/pki-ca/pki_ca_lib.sh"

EXECUTE_T=120
TEST_DIR="/tmp/security_pki_ca_03_no_basic_constraints"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 30 rm -rf "${TEST_DIR}"
    timeout 30 mkdir -p "${TEST_DIR}"
    pki_require_openssl
    pki_make_root_ca "${TEST_DIR}/ca" || exit 1

    # 反例：一张由根 CA 签出、但 basicConstraints=CA:FALSE 的"中间证书"（扩展段 no_ca_ext），
    # 再用它去签叶子证书。签发本身必须能成功（否则测的是签名失败，不是 CA 标志缺失被拒）。
    pki_make_csr "${TEST_DIR}/mid_noca" "intermediate without CA:TRUE" || exit 1
    pki_ca_sign "${TEST_DIR}/mid_noca" "${TEST_DIR}/ca" no_ca_ext || exit 1
    pki_make_csr "${TEST_DIR}/leaf_under_noca" localhost || exit 1
    pki_x509_sign "${TEST_DIR}/leaf_under_noca" "${TEST_DIR}/mid_noca/cert.pem" \
        "${TEST_DIR}/mid_noca/key.pem" "${TEST_DIR}/ca/ca.cnf" leaf_ext || exit 1

    # 对照组：同样的两跳链路，中间证书带 CA:TRUE（扩展段 inter_ext），verify 必须通过。
    pki_make_csr "${TEST_DIR}/mid_ca" "intermediate with CA:TRUE" || exit 1
    pki_ca_sign "${TEST_DIR}/mid_ca" "${TEST_DIR}/ca" inter_ext || exit 1
    pki_make_csr "${TEST_DIR}/leaf_under_ca" localhost || exit 1
    pki_x509_sign "${TEST_DIR}/leaf_under_ca" "${TEST_DIR}/mid_ca/cert.pem" \
        "${TEST_DIR}/mid_ca/key.pem" "${TEST_DIR}/ca/ca.cnf" leaf_ext || exit 1

    LOG_INFO "无 CA:TRUE 的中间证书与合法两跳链路已在 ${TEST_DIR} 现场构造"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    timeout 60 openssl x509 -in "${TEST_DIR}/mid_noca/cert.pem" -noout -text >"${TEST_DIR}/mid_noca.txt" 2>&1
    LOG_INFO "反例中间证书 basicConstraints: $(grep -A1 'Basic Constraints' "${TEST_DIR}/mid_noca.txt" | tr '\n' ' ')"

    bad_rc=0
    timeout 60 openssl verify -CAfile "${TEST_DIR}/ca/ca.pem" \
        -untrusted "${TEST_DIR}/mid_noca/cert.pem" "${TEST_DIR}/leaf_under_noca/cert.pem" \
        >"${TEST_DIR}/bad.out" 2>&1 || bad_rc=$?
    bad_out=$(tr '\n' ' ' <"${TEST_DIR}/bad.out")
    LOG_INFO "无 CA:TRUE 链校验: rc=${bad_rc} 输出='${bad_out}'"

    good_rc=0
    timeout 60 openssl verify -CAfile "${TEST_DIR}/ca/ca.pem" \
        -untrusted "${TEST_DIR}/mid_ca/cert.pem" "${TEST_DIR}/leaf_under_ca/cert.pem" \
        >"${TEST_DIR}/good.out" 2>&1 || good_rc=$?
    good_out=$(tr '\n' ' ' <"${TEST_DIR}/good.out")
    LOG_INFO "合法两跳链校验: rc=${good_rc} 输出='${good_out}'"

    # 一条判定里两步都用 openssl verify：先证"同样的 verify 参数下合法两跳链路通过"，
    # 再判"中间证书缺 CA:TRUE 的链路必须被拒"。没有对照组时，参数写错也会让反例
    # 失败，那是假通过。两步合成一条 CHECK_RESULT，避免一例多条判定。
    result=1
    detail="两步结论不成立"
    if [ "${good_rc}" -ne 0 ]; then
        detail="对照组（带 CA:TRUE 的中间证书）未通过 (rc=${good_rc}), verify 参数或链路构造有问题"
    elif [ "${bad_rc}" -eq 0 ]; then
        detail="缺 CA:TRUE 的中间证书签出的叶子竟然通过校验 (rc=0)"
    elif grep -qiE 'invalid CA certificate|error 79|not a CA|invalid CA' "${TEST_DIR}/bad.out"; then
        result=0
        detail="缺 CA:TRUE 的中间证书被拒，原因为 invalid CA certificate"
    else
        detail="反例被拒但原因不是 CA 标志 (rc=${bad_rc})"
    fi

    echo "object=intermediate-without-basicConstraints expected=verify-rejected-with-invalid-CA actual-bad-rc=${bad_rc} actual-good-rc=${good_rc} detail=${detail}" \
        >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "期望缺 basicConstraints CA:TRUE 的中间证书签出的叶子被 verify 以 invalid CA 拒绝, 且合法两跳链路通过; 实测 bad rc=${bad_rc} good rc=${good_rc}, 判定='${detail}', bad 输出='${bad_out}', good 输出='${good_out}'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 30 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
