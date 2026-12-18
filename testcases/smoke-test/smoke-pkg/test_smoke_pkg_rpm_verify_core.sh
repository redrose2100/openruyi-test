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
# @Desc      :   Smoke test: rpm -V finds no missing or corrupted file in core packages
# @TC        :   TC-SMOKE-PKG-04
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=120
TEST_DIR="/tmp/smoke_pkg_rpm_verify_core"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    rpm -V bash coreutils >"${TEST_DIR}/verify.log" 2>"${TEST_DIR}/verify.err"
    verify_rc=$?
    missing=$(grep -c 'missing' "${TEST_DIR}/verify.log")
    corrupted=$(awk '$1 ~ /^..5/ && $2 !~ /^c$/ {print}' "${TEST_DIR}/verify.log" | wc -l)
    checked=$(grep -c . "${TEST_DIR}/verify.log")

    test "${verify_rc}" -le 1 && test "${missing}" -eq 0 && test "${corrupted}" -eq 0
    CHECK_RESULT $? 0 0 "bash/coreutils 文件校验不应有缺失或摘要不符, 实际: rc=${verify_rc} missing=${missing} corrupted=${corrupted} discrepancies=${checked} log='$(head -n 5 "${TEST_DIR}/verify.log" | tr '\n' '|')' stderr='$(cat "${TEST_DIR}/verify.err")'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
