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
# @Desc      :   Security test: no installed package is signed with a SHA-1/MD5 digest; SHA-256 or stronger is required
# @TC        :   TC-SEC-SCW2-08
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/supply/supply-chain-w2/supply_chain_w2_lib.sh"

EXECUTE_T=180
TEST_DIR="/tmp/sec_supply_chain_w2_08_digest_algo"
SIGS="${TEST_DIR}/signatures.txt"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    scw2_require_rpm
    scw2_sig_fields "${SIGS}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    signed=0
    weak=""
    detail=""
    while IFS=$'\t' read -r pkg desc; do
        [ "${pkg}" = "gpg-pubkey" ] && continue
        case "${desc}" in
            '' | '(none)' | *'NOT OK'*) continue ;;
        esac
        signed=$((signed + 1))
        digest=$(scw2_sig_digest "${desc}")
        detail="${detail}${pkg}=${digest:-?} "
        case "${digest}" in
            SHA256 | SHA384 | SHA512) ;;
            *) weak="${weak}${pkg}=${digest:-<unparsed>}(${desc}) " ;;
        esac
    done <"${SIGS}"

    LOG_INFO "已签名包 ${signed} 个, 弱摘要清单: ${weak:-<none>}"

    result=1
    if [ "${signed}" -ge 1 ] && [ -z "${weak}" ]; then
        result=0
    fi
    printf 'object=package-signature-digest expected=SHA256+ actual_signed=%s weak=%s\n' \
        "${signed}" "${weak:-none}" >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "期望已安装包的签名摘要算法均为 SHA256/SHA384/SHA512, 实测已签名 ${signed} 个, 弱/不可解析: '${weak:-<none>}'" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
