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
# @Desc      :   Smoke test: rpm -V confirms installed file digests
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

    # 已安装包没有可校验的签名，checksig 只针对 .rpm 文件；这里校验已装文件的摘要。
    # mode/user/size/mtime 易受打包差异影响，只保留摘要校验。
    rpm -V --nodeps --nomode --nouser --nogroup --nosize --nomtime --nolinkto bash >"${TEST_DIR}/verify.log" 2>"${TEST_DIR}/verify.err"
    verify_rc=$?
    diff_lines=$(wc -l <"${TEST_DIR}/verify.log")
    test "${verify_rc}" -eq 0 && test "${diff_lines}" -eq 0
    CHECK_RESULT $? 0 0 "rpm -V(仅摘要) bash 应无差异, 实际: rc=${verify_rc} lines=${diff_lines} out='$(cat "${TEST_DIR}/verify.log")' stderr='$(cat "${TEST_DIR}/verify.err")'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
