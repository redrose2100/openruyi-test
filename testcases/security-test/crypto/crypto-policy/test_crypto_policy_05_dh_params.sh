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
# @Desc      :   Security test: every DH parameter file shipped with the distribution is at least 2048 bit
# @TC        :   TC-SEC-CP-05
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/crypto/crypto-policy/crypto_policy_lib.sh"

EXECUTE_T=180
TEST_DIR="/tmp/security_crypto_policy_05_dh_params"

# 口径（按 S5 规格）：系统提供了 DH 参数文件时，位数必须 ≥ 2048；
# 系统没有提供任何 DH 参数文件时打印搜索路径并按"未提供"记录（不判红）。
# 但"配置文件引用了 DH 参数文件而文件不存在"必须判红——那是配置指向空气。

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 30 rm -rf "${TEST_DIR}"
    timeout 30 mkdir -p "${TEST_DIR}"
    cp_require_openssl
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    : >"${TEST_DIR}/dh_files.txt"
    # 常见落点（RHEL 系 / 通用 openssl 布局）+ 目录扫描。
    for one in \
        /etc/pki/dhparam/dhparam.pem \
        /etc/pki/dhparam2048.pem \
        /etc/pki/tls/dhparam.pem \
        /etc/pki/dh/dhparam.pem \
        /etc/ssl/dhparam.pem \
        /etc/openssl/dhparam.pem \
        /etc/dhparam.pem \
        /etc/dhparam2048.pem; do
        [ -s "${one}" ] && printf '%s\n' "${one}" >>"${TEST_DIR}/dh_files.txt"
    done
    for dir in /etc/pki/dhparam /etc/ssl/dhparam /etc/dhparam /usr/share/dhparam; do
        [ -d "${dir}" ] || continue
        while IFS= read -r one; do
            printf '%s\n' "${one}" >>"${TEST_DIR}/dh_files.txt"
        done < <(timeout 30 find "${dir}" -maxdepth 1 -type f \( -name '*.pem' -o -name '*.param' -o -name 'dhparam*' \) 2>/dev/null | sort)
    done
    sort -u -o "${TEST_DIR}/dh_files.txt" "${TEST_DIR}/dh_files.txt"

    # openssl 配置文件里引用到的 DH 参数文件路径（用于发现"引用了但文件不在"）。
    : >"${TEST_DIR}/cnf_refs.txt"
    for cnf in /etc/pki/tls/openssl.cnf "$(cp_openssldir)/openssl.cnf"; do
        [ -r "${cnf}" ] || continue
        timeout 30 grep -oE '/[A-Za-z0-9._/-]*[Dd][Hh][A-Za-z0-9._/-]*' "${cnf}" 2>/dev/null |
            grep -viE '/(dhparam|dh)\.(c|h|html)$' >>"${TEST_DIR}/cnf_refs.txt"
    done
    sort -u -o "${TEST_DIR}/cnf_refs.txt" "${TEST_DIR}/cnf_refs.txt"

    dh_count=$(wc -l <"${TEST_DIR}/dh_files.txt")
    LOG_INFO "搜索到的 DH 参数文件 (${dh_count}): $(tr '\n' ' ' <"${TEST_DIR}/dh_files.txt" | head -c 400)"
    LOG_INFO "openssl.cnf 里引用的 DH 路径: $(tr '\n' ' ' <"${TEST_DIR}/cnf_refs.txt" | head -c 400)"

    # 逐个解析位数。
    : >"${TEST_DIR}/bits.txt"
    unparsable=0
    while IFS= read -r one; do
        [ -n "${one}" ] || continue
        timeout 60 openssl dhparam -in "${one}" -text -noout >"${TEST_DIR}/dh.out" 2>&1
        rc=$?
        if [ "${rc}" -ne 0 ]; then
            printf '%s unparsable rc=%s\n' "${one}" "${rc}" >>"${TEST_DIR}/bits.txt"
            unparsable=$((unparsable + 1))
            continue
        fi
        bits=$(sed -n 's/^.*DH Parameters: *(\([0-9][0-9]*\) bit).*$/\1/p' "${TEST_DIR}/dh.out" | head -n 1)
        if [ -z "${bits}" ]; then
            bits=$(sed -n 's/^.*(\([0-9][0-9]*\) bit).*$/\1/p' "${TEST_DIR}/dh.out" | head -n 1)
        fi
        if [ -z "${bits}" ]; then
            printf '%s unparsable (no bit count)\n' "${one}" >>"${TEST_DIR}/bits.txt"
            unparsable=$((unparsable + 1))
        else
            printf '%s %s\n' "${one}" "${bits}" >>"${TEST_DIR}/bits.txt"
        fi
    done <"${TEST_DIR}/dh_files.txt"
    LOG_INFO "DH 参数位数明细: $(tr '\n' '|' <"${TEST_DIR}/bits.txt" | head -c 500)"

    missing_refs=""
    while IFS= read -r one; do
        [ -n "${one}" ] || continue
        case "${one}" in
            *dhparam* | *DHparam* | *DH*)
                if [ ! -s "${one}" ]; then
                    missing_refs="${missing_refs} ${one}"
                fi
                ;;
        esac
    done <"${TEST_DIR}/cnf_refs.txt"

    min_bits=""
    while read -r _path bits; do
        case "${bits}" in
            '' | *[!0-9]*) continue ;;
        esac
        if [ -z "${min_bits}" ] || [ "${bits}" -lt "${min_bits}" ]; then
            min_bits="${bits}"
        fi
    done <"${TEST_DIR}/bits.txt"

    result=1
    detail="结论不成立"
    if [ -n "${missing_refs}" ]; then
        detail="openssl.cnf 引用了不存在的 DH 参数文件:${missing_refs}"
    elif [ "${unparsable}" -gt 0 ]; then
        detail="有 DH 参数文件无法解析 (${unparsable} 个): $(grep -i unparsable "${TEST_DIR}/bits.txt" | tr '\n' '|' | head -c 300)"
    elif [ "${dh_count}" -eq 0 ]; then
        # 规格明确：系统未提供 DH 参数文件时按"未提供"记录，不判红。
        result=0
        detail="系统未提供 DH 参数文件（按未提供记录，不判红）"
    elif [ -z "${min_bits}" ]; then
        detail="有 DH 参数文件但一个位数都没解析出来: $(tr '\n' '|' <"${TEST_DIR}/bits.txt" | head -c 300)"
    elif [ "${min_bits}" -lt 2048 ]; then
        detail="最弱 DH 参数只有 ${min_bits} 位 (<2048)"
    else
        result=0
        detail="最弱 DH 参数 ${min_bits} 位 (>=2048)"
    fi

    echo "object=dh-params expected=min-bits>=2048-or-none-provided actual-files=${dh_count} actual-min-bits=${min_bits:-none} detail=${detail}" \
        >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "期望系统自带 DH 参数位数 >=2048（未提供时按未提供记录）: 实测 DH 参数文件 ${dh_count} 个, 最弱 ${min_bits:-无} 位, 明细='$(tr '\n' '|' <"${TEST_DIR}/bits.txt" | head -c 400)', 判定='${detail}'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 30 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
