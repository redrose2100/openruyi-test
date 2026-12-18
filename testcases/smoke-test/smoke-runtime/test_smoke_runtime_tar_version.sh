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
# @Desc      :   Smoke test: tar reports its implementation and archives a file
# @TC        :   TC-SMOKE-RUNTIME-09
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_runtime_tar_version"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}/data"
    printf 'runtime tar payload\n' >"${TEST_DIR}/data/payload.txt"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    tar --version >"${TEST_DIR}/version.log" 2>"${TEST_DIR}/tar.err"
    version_rc=$?
    version_line=$(head -n 1 "${TEST_DIR}/version.log")
    tar -cf "${TEST_DIR}/data.tar" -C "${TEST_DIR}/data" payload.txt >>"${TEST_DIR}/tar.err" 2>&1
    create_rc=$?
    tar -tf "${TEST_DIR}/data.tar" >"${TEST_DIR}/listing.log" 2>>"${TEST_DIR}/tar.err"
    list_rc=$?
    listed=$(grep -c 'payload.txt' "${TEST_DIR}/listing.log")

    test "${version_rc}" -eq 0 && test "${create_rc}" -eq 0 && test "${list_rc}" -eq 0 && test "${listed}" -eq 1 &&
        printf '%s\n' "${version_line}" | grep -qiE '(GNU tar|bsdtar)'
    CHECK_RESULT $? 0 0 "tar 应报告 GNU tar/bsdtar 并能打包列出 payload.txt, 实际: version_rc=${version_rc} create_rc=${create_rc} list_rc=${list_rc} listed=${listed} version='${version_line}' stderr='$(cat "${TEST_DIR}/tar.err")'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
