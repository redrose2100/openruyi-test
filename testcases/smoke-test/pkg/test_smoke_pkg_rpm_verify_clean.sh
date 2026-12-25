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
# @Date      :   2026-12-26
# @License   :   Mulan PSL v2
# @Desc      :   Smoke test: rpm -V reports no modification for the package owning bash
# @TC        :   TC-SMOKE-PKG-13
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=120
TEST_DIR="/tmp/smoke_pkg_rpm_verify_clean"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    bash_path=$(command -v bash 2>"${TEST_DIR}/which.err")
    owner=$(rpm -qf "${bash_path}" 2>>"${TEST_DIR}/which.err")
    owner_rc=$?
    # 只校验拥有 /usr/bin/bash 的那个包；输出非空说明文件被改过或权限/属主变了。
    rpm -V "${owner}" >"${TEST_DIR}/verify.log" 2>"${TEST_DIR}/verify.err"
    verify_rc=$?
    changed=$(grep -c . "${TEST_DIR}/verify.log")

    test "${owner_rc}" -eq 0 && test "${verify_rc}" -eq 0 && test "${changed}" -eq 0
    CHECK_RESULT $? 0 0 "rpm -V 对 bash 所属包应无任何修改报告, 实际: bash='${bash_path}' owner='${owner}' owner_rc=${owner_rc} verify_rc=${verify_rc} changed_lines=${changed} output='$(tr '\n' '|' <"${TEST_DIR}/verify.log")' stderr='$(tr '\n' '|' <"${TEST_DIR}/verify.err")'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
