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
# @Desc      :   Security test: every installed package except the rpmdb key pseudo-package carries a valid signature (unsigned count == 0)
# @TC        :   TC-SEC-SCW2-07
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/supply/supply-chain-w2/supply_chain_w2_lib.sh"

EXECUTE_T=180
TEST_DIR="/tmp/sec_supply_chain_w2_07_sig_coverage"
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

    total=0
    signed=0
    unsigned=""
    while IFS=$'\t' read -r pkg desc; do
        [ "${pkg}" = "gpg-pubkey" ] && continue
        total=$((total + 1))
        case "${desc}" in
            '' | '(none)' | *'NOT OK'* | *'MISSING KEYS'*)
                unsigned="${unsigned}${pkg} "
                ;;
            *)
                signed=$((signed + 1))
                ;;
        esac
    done <"${SIGS}"

    LOG_INFO "已安装包(不含 gpg-pubkey) ${total} 个, 有签名 ${signed} 个, 无签名 ${total}-${signed} 个: ${unsigned:-<none>}"

    result=1
    if [ "${total}" -ge 1 ] && [ "${signed}" -eq "${total}" ] && [ -z "${unsigned}" ]; then
        result=0
    fi
    printf 'object=installed-pkg-signature-coverage expected=unsigned==0 actual_total=%s signed=%s unsigned=%s\n' \
        "${total}" "${signed}" "${unsigned:-none}" >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "期望所有已安装包都带签名 (unsigned=0), 实测 ${total} 个包中已签名 ${signed} 个, 未签名: '${unsigned:-<none>}'" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
