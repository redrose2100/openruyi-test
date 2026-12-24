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
# @Desc      :   Security test: dnf's effective protected_packages keeps the package manager itself protected from removal
# @TC        :   TC-SEC-SCW2-15
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/supply/supply-chain-w2/supply_chain_w2_lib.sh"

EXECUTE_T=120
TEST_DIR="/tmp/sec_supply_chain_w2_15_protected"
DUMP="${TEST_DIR}/dnf-dump.txt"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    scw2_require_rpm
    supply_dnf_dump "${DUMP}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    protected=$(supply_dump_get "${DUMP}" "main" "protected_packages")
    LOG_INFO "protected_packages='${protected:-<undefined>}'"

    result=1
    case "${protected}" in
        '' | '(none)')
            LOG_ERROR "protected_packages 未生效 (期望含 dnf, 实测 '${protected:-<undefined>}')"
            ;;
        *[Dd][Nn][Ff]*) result=0 ;;
        *)
            LOG_ERROR "protected_packages 不含 dnf (实测 '${protected}')"
            ;;
    esac

    printf 'object=dnf-protected-packages expected=contains-dnf actual=%s\n' \
        "${protected:-undefined}" >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "期望 dnf 生效配置 protected_packages 含 dnf, 实测 '${protected:-<undefined>}'" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
