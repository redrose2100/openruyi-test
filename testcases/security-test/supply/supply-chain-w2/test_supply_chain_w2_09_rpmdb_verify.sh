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
# @Desc      :   Security test: rpm --verifydb reports a consistent rpmdb (rc=0, no error/BAD lines) on a non-empty database
# @TC        :   TC-SEC-SCW2-09
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/supply/supply-chain-w2/supply_chain_w2_lib.sh"

EXECUTE_T=300
TEST_DIR="/tmp/sec_supply_chain_w2_09_verifydb"
OUT="${TEST_DIR}/verifydb.out"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    scw2_require_rpm
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    pkg_count=$(timeout 60 rpm -qa 2>/dev/null | wc -l)
    timeout 240 rpm --verifydb >"${OUT}" 2>&1
    rc=$?
    bad_lines=$(grep -ciE 'error|BAD|corrupt|invalid' "${OUT}" 2>/dev/null || true)
    LOG_INFO "rpmdb 包数 ${pkg_count}; rpm --verifydb rc=${rc}; 异常行 ${bad_lines}: $(head -n 10 "${OUT}" | tr '\n' '|' | head -c 500)"

    result=1
    # 正对照：空 rpmdb 时 verifydb 的 rc=0 不能证明任何东西。
    if [ "${pkg_count}" -ge 1 ] && [ "${rc}" -eq 0 ] && [ "${bad_lines}" -eq 0 ]; then
        result=0
    fi
    printf 'object=rpmdb-consistency expected=verifydb-rc0-no-errors actual_pkgs=%s rc=%s bad_lines=%s\n' \
        "${pkg_count}" "${rc}" "${bad_lines}" >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "期望 rpm --verifydb rc=0 且输出无 error/BAD/corrupt/invalid, 实测 rpmdb 包数 ${pkg_count}, rc=${rc}, 异常行 ${bad_lines}: $(head -n 5 "${OUT}" | tr '\n' '|' | head -c 400)" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
