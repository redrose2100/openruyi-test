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
# @Date      :   2026-12-24
# @License   :   Mulan PSL v2
# @Desc      :   Security test: chrony shared-secret keys use SHA-256 or stronger (no MD5/SHA-1 key material)
# @TC        :   TC-SEC-TSW2-06
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/network/time-sync/time_sync_lib.sh"

EXECUTE_T=300
TEST_DIR="/tmp/sec_time_sync_06_key_algo"
CONF=/etc/chrony.conf

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    if ! tsw2_have_chrony; then
        install_rc=0
        (DNF_INSTALL "chrony") || install_rc=$?
        LOG_INFO "DNF_INSTALL chrony rc=${install_rc}"
    fi
    if [ ! -f "${CONF}" ]; then
        LOG_ERROR "前置缺失: ${CONF} 不存在; dnf list --available chrony 原文: $(timeout 120 dnf list --available chrony 2>&1 | tr '\n' ' ' | head -c 400)"
        exit 1
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    keyfile=$(awk '/^[[:space:]]*keyfile[[:space:]]/ {print $2; exit}' "${CONF}" 2>/dev/null)
    [ -n "${keyfile}" ] || keyfile=/etc/chrony.keys
    nts=$(tsw2_chrony_servers "${CONF}" | grep -c 'nts' || true)

    keys=0
    weak=""
    detail=""
    if [ -f "${keyfile}" ]; then
        while read -r id algo _rest; do
            case "${id}" in '' | '#'*) continue ;; esac
            [ -n "${algo}" ] || continue
            keys=$((keys + 1))
            upper=$(printf '%s' "${algo}" | tr '[:lower:]' '[:upper:]')
            detail="${detail}${id}:${upper} "
            case "${upper}" in
                SHA256 | SHA384 | SHA512) ;;
                *) weak="${weak}${id}:${upper} " ;;
            esac
        done <"${keyfile}"
    fi
    LOG_INFO "密钥 ${keys} 条, NTS 源 ${nts} 条, 弱算法: ${weak:-<none>}; 明细: ${detail:-<none>}"

    result=1
    if [ "${keys}" -ge 1 ]; then
        [ -z "${weak}" ] && result=0
    elif [ "${nts}" -ge 1 ]; then
        # 纯 NTS 部署没有对称密钥，认证强度由 TLS 保证。
        result=0
    fi
    printf 'object=ntp-key-algorithm expected=SHA256+ or NTS actual_keys=%s weak=%s nts=%s\n' \
        "${keys}" "${weak:-none}" "${nts}" >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "期望 chrony 密钥算法为 SHA256+ (或纯 NTS), 实测密钥 ${keys} 条中弱算法: '${weak:-<none>}', NTS 源 ${nts} 条, 明细 '${detail:-<none>}'" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
