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
# @Desc      :   Security test: system CA bundle really drives trust (local CA rejected, then trusted when added)
# @TC        :   TC-SEC-CT-07
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/crypto/crypto-tls/crypto_tls_lib.sh"

EXECUTE_T=120
TEST_DIR="/tmp/security_crypto_tls_07_ca_chain"
CA_BUNDLE=""

# 系统 CA 文件按固定顺序探测，命中哪个就用哪个（openRuyi 的 ca-certificates 走
# ca-trust 树，没有 Fedora 式的 /etc/pki/tls/certs/ca-bundle.crt）。
# 前三条都没有时，才从 `rpm -ql ca-certificates` 里找第一个存在的 *.pem/*.crt。
function find_ca_bundle() {
    local candidate="" first=""
    for candidate in \
        /etc/pki/ca-trust/extracted/pem/tls-ca-bundle.pem \
        /etc/pki/ca-trust/extracted/openssl/ca-bundle.trust.crt \
        /etc/ssl/certs/ca-certificates.crt; do
        if [ -s "${candidate}" ]; then
            printf '%s' "${candidate}"
            return 0
        fi
    done
    while IFS= read -r candidate; do
        if [ -n "${candidate}" ] && [ -s "${candidate}" ]; then
            printf '%s' "${candidate}"
            return 0
        fi
    done <<EOF
$(timeout 30 rpm -ql ca-certificates 2>/dev/null | grep -E '\.(pem|crt)$')
EOF
    return 1
}

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    tls_require_openssl

    CA_BUNDLE=$(find_ca_bundle) || CA_BUNDLE=""
    if [ -z "${CA_BUNDLE}" ]; then
        LOG_ERROR "前置校验失败: 系统 CA 文件全部未命中 (探测顺序: /etc/pki/ca-trust/extracted/pem/tls-ca-bundle.pem, /etc/pki/ca-trust/extracted/openssl/ca-bundle.trust.crt, /etc/ssl/certs/ca-certificates.crt, 然后 rpm -ql ca-certificates 的 *.pem/*.crt); rpm -ql ca-certificates 原文: $(timeout 30 rpm -ql ca-certificates 2>&1)"
        exit 1
    fi
    LOG_INFO "系统 CA 文件命中: ${CA_BUNDLE} ($(wc -l <"${CA_BUNDLE}") 行)"

    tls_make_ca "${TEST_DIR}/ca" || exit 1
    tls_make_signed "${TEST_DIR}/leaf" localhost "${TEST_DIR}/ca" || exit 1
    # 临时 CAfile = 系统 CA 文件 + 本地 CA，只用 /tmp 里的副本，不改系统信任库。
    cat "${CA_BUNDLE}" "${TEST_DIR}/ca/ca.pem" >"${TEST_DIR}/ca-bundle-plus.crt"
    if [ ! -s "${TEST_DIR}/ca-bundle-plus.crt" ]; then
        LOG_ERROR "前置校验失败: 拼接临时 CAfile 失败 (期望 ${TEST_DIR}/ca-bundle-plus.crt 非空)"
        exit 1
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    sys_rc=0
    timeout 30 openssl verify -CAfile "${CA_BUNDLE}" "${TEST_DIR}/leaf/cert.pem" \
        >"${TEST_DIR}/sys.out" 2>&1 || sys_rc=$?
    sys_out=$(tr '\n' ' ' <"${TEST_DIR}/sys.out")
    LOG_INFO "仅系统 CAfile 校验本地 CA 签发的证书: rc=${sys_rc} 输出='${sys_out}'"

    plus_rc=0
    timeout 30 openssl verify -CAfile "${TEST_DIR}/ca-bundle-plus.crt" "${TEST_DIR}/leaf/cert.pem" \
        >"${TEST_DIR}/plus.out" 2>&1 || plus_rc=$?
    plus_out=$(tr '\n' ' ' <"${TEST_DIR}/plus.out")
    LOG_INFO "系统 CAfile+本地 CA 校验同一证书: rc=${plus_rc} 输出='${plus_out}'"

    # 两步合成一条判定：只有"系统 CAfile 不信任本地 CA"且"加入本地 CA 后通过"同时成立，
    # 才能证明 -CAfile 真的在起作用（第一步排除空 CA 文件导致的通过，第二步排除
    # 空 CA 文件导致的失败）。所以本用例的两步都写在这里，最终只有一条 CHECK_RESULT。
    result=1
    detail="两步结论不成立"
    if grep -qiE 'Could not open|Error loading file' "${TEST_DIR}/sys.out" "${TEST_DIR}/plus.out"; then
        detail="CA 文件或证书文件未能加载"
    elif [ "${sys_rc}" -eq 0 ]; then
        detail="系统 CAfile 竟然信任本地自建 CA (rc=0), CAfile 未生效"
    elif [ "${plus_rc}" -ne 0 ]; then
        detail="把本地 CA 加进 CAfile 后仍未通过 (rc=${plus_rc}), 校验链未生效"
    else
        result=0
        detail="系统 CAfile 拒绝本地 CA, 加入后通过"
    fi

    echo "object=system-CAfile(${CA_BUNDLE}) expected=reject-then-accept actual-sys-rc=${sys_rc} actual-plus-rc=${plus_rc}" \
        >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "系统 CA 链期望: 仅系统 CAfile 拒绝(rc≠0) + 加入本地 CA 后通过(rc=0), 实测 sys rc=${sys_rc} plus rc=${plus_rc}, 判定='${detail}', sys 输出='${sys_out}', plus 输出='${plus_out}'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
