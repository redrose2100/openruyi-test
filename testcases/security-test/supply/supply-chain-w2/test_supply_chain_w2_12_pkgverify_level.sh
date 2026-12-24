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
# @Desc      :   Security test: the rpm verification macro demands signature-level checking (not the weak 'none'/'digest' level)
# @TC        :   TC-SEC-SCW2-12
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/supply/supply-chain-w2/supply_chain_w2_lib.sh"

EXECUTE_T=120
TEST_DIR="/tmp/sec_supply_chain_w2_12_pkgverify"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    scw2_require_rpm
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    level=$(timeout 30 rpm --eval '%{?_pkgverify_level}' 2>"${TEST_DIR}/eval.err" | tr -d '[:space:]')
    flags=$(timeout 30 rpm --eval '%{?_pkgverify_flags}' 2>/dev/null | tr -d '[:space:]')
    LOG_INFO "rpm _pkgverify_level='${level}' _pkgverify_flags='${flags}'"

    result=1
    case "${level}" in
        all | signature) result=0 ;;
        '') LOG_ERROR "rpm _pkgverify_level 未定义 (期望 signature 或 all, 实测空); rpm --eval stderr: $(tr '\n' ' ' <"${TEST_DIR}/eval.err" | head -c 300)" ;;
        *) LOG_ERROR "rpm _pkgverify_level=${level} 低于 signature (期望 signature 或 all)" ;;
    esac

    printf 'object=rpm-pkgverify-level expected=signature|all actual=%s flags=%s\n' \
        "${level:-<undefined>}" "${flags:-<undefined>}" >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "期望 rpm 包校验级别 _pkgverify_level ∈ {signature, all}, 实测 '${level:-<undefined>}' (_pkgverify_flags='${flags:-<undefined>}')" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
