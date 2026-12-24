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
# @Desc      :   Security test: every key that signed an installed package is actually present in the rpmdb trust store (no NOKEY packages)
# @TC        :   TC-SEC-SCW2-06
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/supply/supply-chain-w2/supply_chain_w2_lib.sh"

EXECUTE_T=180
TEST_DIR="/tmp/sec_supply_chain_w2_06_key_coverage"
SIGS="${TEST_DIR}/signatures.txt"
DBKEYS="${TEST_DIR}/rpmdb-keys.txt"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    scw2_require_rpm
    scw2_sig_fields "${SIGS}"
    timeout 60 rpm -q gpg-pubkey --qf '%{VERSION}\n' 2>/dev/null | tr '[:upper:]' '[:lower:]' | sort -u >"${DBKEYS}" || true
    LOG_INFO "rpmdb 中的公钥 $(grep -c . "${DBKEYS}" 2>/dev/null || true) 个: $(tr '\n' ' ' <"${DBKEYS}")"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    signed=0
    missing=""
    used="${TEST_DIR}/used-keys.txt"
    : >"${used}"
    while IFS=$'\t' read -r pkg desc; do
        [ "${pkg}" = "gpg-pubkey" ] && continue
        case "${desc}" in
            '' | '(none)' | *'NOT OK'*) continue ;;
        esac
        keyid=$(scw2_sig_keyid "${desc}")
        [ -n "${keyid}" ] || continue
        signed=$((signed + 1))
        printf '%s\n' "${keyid}" >>"${used}"
        if ! grep -qx "${keyid}" "${DBKEYS}"; then
            missing="${missing}${pkg}:${keyid} "
        fi
    done <"${SIGS}"
    used_unique=$(sort -u "${used}" | wc -l)
    db_count=$(grep -c . "${DBKEYS}" 2>/dev/null || true)
    LOG_INFO "已签名包 ${signed} 个, 用到不同 key ${used_unique} 个; 缺 key 的包: ${missing:-<none>}"

    result=1
    # 正对照：必须有签名包、rpmdb 必须有公钥，否则"没缺 key"不成立为证据。
    if [ "${signed}" -ge 1 ] && [ "${db_count}" -ge 1 ] && [ -z "${missing}" ]; then
        result=0
    fi
    printf 'object=rpmdb-key-coverage expected=signed-pkg-key-present actual_signed=%s distinct_keys=%s rpmdb_keys=%s missing=%s\n' \
        "${signed}" "${used_unique}" "${db_count}" "${missing:-none}" >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "期望每个已签名安装包的 key 都在 rpmdb (rpm -q gpg-pubkey) 中, 实测已签名包 ${signed} 个、rpmdb 公钥 ${db_count} 个, 缺 key: '${missing:-<none>}'" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
