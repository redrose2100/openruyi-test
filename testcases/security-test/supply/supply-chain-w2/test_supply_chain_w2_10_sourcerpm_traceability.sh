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
# @Desc      :   Security test: every installed binary package records a source RPM, so its build provenance is traceable
# @TC        :   TC-SEC-SCW2-10
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/supply/supply-chain-w2/supply_chain_w2_lib.sh"

EXECUTE_T=180
TEST_DIR="/tmp/sec_supply_chain_w2_10_sourcerpm"
QF="${TEST_DIR}/sourcerpm.txt"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    scw2_require_rpm
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    timeout 180 rpm -qa --qf '%{NAME}\t%{SOURCERPM}\n' >"${QF}" 2>"${TEST_DIR}/rpm.err"
    total=0
    missing=""
    while IFS=$'\t' read -r pkg src; do
        [ "${pkg}" = "gpg-pubkey" ] && continue
        total=$((total + 1))
        case "${src}" in
            '' | '(none)') missing="${missing}${pkg} " ;;
        esac
    done <"${QF}"
    LOG_INFO "已安装包 ${total} 个, 无 SOURCERPM 的: ${missing:-<none>}"

    result=1
    if [ "${total}" -ge 1 ] && [ -z "${missing}" ]; then
        result=0
    fi
    printf 'object=source-rpm-traceability expected=all-nonempty actual_total=%s missing=%s\n' \
        "${total}" "${missing:-none}" >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "期望每个已安装包都有非空 SOURCERPM (可回溯源码包), 实测 ${total} 个包中缺少: '${missing:-<none>}'" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
