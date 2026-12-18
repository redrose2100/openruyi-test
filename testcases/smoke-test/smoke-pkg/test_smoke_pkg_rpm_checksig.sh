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
# @Date      :   2026-12-18
# @License   :   Mulan PSL v2
# @Desc      :   Smoke test: rpm --checksig confirms digests of an installed package
# @TC        :   TC-SMOKE-PKG-08
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_pkg_rpm_checksig"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    rpm -q --checksig bash >"${TEST_DIR}/checksig.log" 2>"${TEST_DIR}/checksig.err"
    checksig_rc=$?
    ok_fields=$(grep -cE '(digests|signatures) OK' "${TEST_DIR}/checksig.log")
    bad_fields=$(grep -ciE 'NOT OK|BAD|MISSING KEY' "${TEST_DIR}/checksig.log")

    test "${checksig_rc}" -eq 0 && test "${ok_fields}" -ge 1 && test "${bad_fields}" -eq 0
    CHECK_RESULT $? 0 0 "rpm -q --checksig bash 应报告摘要校验 OK 且无 BAD, 实际: rc=${checksig_rc} ok=${ok_fields} bad=${bad_fields} output='$(cat "${TEST_DIR}/checksig.log")' stderr='$(cat "${TEST_DIR}/checksig.err")'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
