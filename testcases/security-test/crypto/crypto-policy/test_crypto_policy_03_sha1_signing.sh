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
# @Desc      :   Security test: SHA-1 cannot be used to sign certificates under the default policy
# @TC        :   TC-SEC-CP-03
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/crypto/crypto-policy/crypto_policy_lib.sh"

EXECUTE_T=120
TEST_DIR="/tmp/security_crypto_policy_03_sha1_signing"

# 判据取"能不能真的签出来"，而不是解析 `openssl list -signature-algorithms`：
# OpenSSL 3 的 list 输出是 provider 支持的算法全集（默认 provider 一定列出
# RSA-SHA1/ECDSA-SHA1），与"当前策略下是否允许"无关，拿它当判据必然恒红且没有
# 定位价值。实测集合仍然打印，作为失败时的举证材料。
function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 30 rm -rf "${TEST_DIR}"
    timeout 30 mkdir -p "${TEST_DIR}"
    cp_require_openssl
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    # 证据 1：provider 支持的签名算法集合里 SHA-1 变体（只作举证）。
    timeout 60 openssl list -signature-algorithms >"${TEST_DIR}/sigalg.txt" 2>&1
    sigalg_rc=$?
    timeout 60 grep -iE 'RSA-SHA-?1|ECDSA-SHA-?1|DSA-SHA-?1' "${TEST_DIR}/sigalg.txt" >"${TEST_DIR}/sigalg_sha1.txt"
    sigalg_sha1=$(wc -l <"${TEST_DIR}/sigalg_sha1.txt")

    # 证据 2：TLS 套件里以 SHA1 作 MAC 的条目数（只作举证）。
    cp_dump_ciphers "${TEST_DIR}/ciphers.txt"
    ciphers_sha1=$(awk '$0 ~ /Mac=SHA1/' "${TEST_DIR}/ciphers.txt" | wc -l)
    LOG_INFO "证据: list -signature-algorithms rc=${sigalg_rc}, SHA-1 变体条目=${sigalg_sha1}; 套件里 Mac=SHA1 条目=${ciphers_sha1}"

    # 反例：真用 SHA-1 签一张自签证书。
    sha1_rc=0
    timeout 60 openssl req -x509 -sha1 -newkey rsa:2048 -nodes \
        -keyout "${TEST_DIR}/sha1.key" -out "${TEST_DIR}/sha1.pem" \
        -days 1 -subj "/CN=sha1-probe" >"${TEST_DIR}/sha1.log" 2>&1 || sha1_rc=$?
    sha1_alg=""
    if [ -s "${TEST_DIR}/sha1.pem" ]; then
        sha1_alg=$(timeout 30 openssl x509 -in "${TEST_DIR}/sha1.pem" -noout -text 2>/dev/null |
            sed -n 's/^[[:space:]]*Signature Algorithm: *//p' | head -n 1)
    fi
    LOG_INFO "SHA-1 签发尝试: rc=${sha1_rc}, 产出证书签名算法='${sha1_alg}', 输出='$(tr '\n' ' ' <"${TEST_DIR}/sha1.log" | tail -c 400)'"

    # 对照组：同一命令换 -sha256 必须成功且证书签名算法是 sha256 系列。
    sha256_rc=0
    timeout 60 openssl req -x509 -sha256 -newkey rsa:2048 -nodes \
        -keyout "${TEST_DIR}/sha256.key" -out "${TEST_DIR}/sha256.pem" \
        -days 1 -subj "/CN=sha256-probe" >"${TEST_DIR}/sha256.log" 2>&1 || sha256_rc=$?
    sha256_alg=""
    if [ -s "${TEST_DIR}/sha256.pem" ]; then
        sha256_alg=$(timeout 30 openssl x509 -in "${TEST_DIR}/sha256.pem" -noout -text 2>/dev/null |
            sed -n 's/^[[:space:]]*Signature Algorithm: *//p' | head -n 1)
    fi
    LOG_INFO "SHA-256 对照签发: rc=${sha256_rc}, 产出证书签名算法='${sha256_alg}'"

    # 一条判定里两步都用 openssl req：先证"同样的命令换 sha256 能签出来"（对照组），
    # 再判"sha1 不能用于证书签名"。没有对照组时，参数写错也会让 sha1 失败，那是假通过。
    result=1
    detail="结论不成立"
    if [ "${sha256_rc}" -ne 0 ] || ! printf '%s' "${sha256_alg}" | grep -qi 'sha256'; then
        detail="对照组 sha256 签发未成功 (rc=${sha256_rc}, alg='${sha256_alg}'), 命令或 openssl 本身有问题"
    elif [ "${sha1_rc}" -eq 0 ] && printf '%s' "${sha1_alg}" | grep -qi 'sha1'; then
        detail="SHA-1 仍可用于证书签名 (签发成功且证书签名算法='${sha1_alg}')"
    elif [ "${sha1_rc}" -eq 0 ] && [ -z "${sha1_alg}" ]; then
        detail="SHA-1 签发返回 0 但证书不可解析，无法判断"
    else
        result=0
        detail="SHA-1 不能用于证书签名 (rc=${sha1_rc}, 证书签名算法='${sha1_alg:-未产出}')"
    fi

    echo "object=sha1-cert-signing expected=unusable actual-sha1-rc=${sha1_rc} actual-sha1-alg='${sha1_alg}' actual-sha256-rc=${sha256_rc} detail=${detail}" \
        >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "期望 SHA-1 不能用于证书签名 (openssl req -x509 -sha1 被拒或产出的证书签名算法不是 sha1), 且 sha256 对照签发成功; 实测 sha1 rc=${sha1_rc} 算法='${sha1_alg}' sha256 rc=${sha256_rc} 算法='${sha256_alg}', 判定='${detail}'; 实测集合: list -signature-algorithms 的 SHA-1 变体 ${sigalg_sha1} 条 $(head -n 2 "${TEST_DIR}/sigalg_sha1.txt" | tr '\n' '|' | head -c 300), 套件 Mac=SHA1 ${ciphers_sha1} 条; sha1 输出='$(tr '\n' ' ' <"${TEST_DIR}/sha1.log" | tail -c 400)'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 30 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
