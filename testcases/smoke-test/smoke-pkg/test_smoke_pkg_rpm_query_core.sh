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
# @Desc      :   Smoke test: the core runtime packages are present in the rpm database
# @TC        :   TC-SMOKE-PKG-03
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_pkg_rpm_query_core"
CORE_PKGS="bash coreutils systemd rpm"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    # shellcheck disable=SC2086
    rpm -q ${CORE_PKGS} >"${TEST_DIR}/query.log" 2>"${TEST_DIR}/query.err"
    query_rc=$?
    installed=$(grep -c '^[A-Za-z0-9]' "${TEST_DIR}/query.log")
    missing=$(grep -c 'is not installed' "${TEST_DIR}/query.log")

    test "${query_rc}" -eq 0 && test "${missing}" -eq 0 && test "${installed}" -eq 4
    CHECK_RESULT $? 0 0 "bash/coreutils/systemd/rpm 应全部已安装, 实际: rc=${query_rc} installed=${installed}/4 missing=${missing} output='$(tr '\n' '|' <"${TEST_DIR}/query.log")' stderr='$(cat "${TEST_DIR}/query.err")'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
