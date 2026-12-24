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
# @Desc      :   Security test: dnf keeps at least 2 kernels (installonly_limit>=2) and treats kernel as installonly, so a bad update can be rolled back
# @TC        :   TC-SEC-SCW2-14
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/supply/supply-chain-w2/supply_chain_w2_lib.sh"

EXECUTE_T=150
TEST_DIR="/tmp/sec_supply_chain_w2_14_installonly"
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

    limit=$(supply_dump_get "${DUMP}" "main" "installonly_limit")
    pkgs=$(supply_dump_get "${DUMP}" "main" "installonlypkgs")
    LOG_INFO "installonly_limit='${limit:-<undefined>}' installonlypkgs='${pkgs:-<undefined>}'"

    limit_ok=1
    case "${limit}" in
        '' | *[!0-9]*) limit_ok=0 ;;
        *)
            [ "${limit}" -ge 2 ] && limit_ok=0
            ;;
    esac
    kernel_ok=1
    case "${pkgs}" in
        *[Kk][Ee][Rr][Nn][Ee][Ll]*) kernel_ok=0 ;;
    esac
    LOG_INFO "limit_ok=${limit_ok} (0=合规) kernel_ok=${kernel_ok} (0=合规)"

    result=1
    if [ "${limit_ok}" -eq 0 ] && [ "${kernel_ok}" -eq 0 ]; then
        result=0
    fi
    printf 'object=dnf-installonly expected=limit>=2+kernel-installonly actual_limit=%s actual_pkgs=%s\n' \
        "${limit:-undefined}" "${pkgs:-undefined}" >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "期望 dnf 生效配置 installonly_limit≥2 且 installonlypkgs 含 kernel, 实测 limit='${limit:-<undefined>}' pkgs='${pkgs:-<undefined>}'" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
