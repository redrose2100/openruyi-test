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
# @Desc      :   Smoke test: the root filesystem accepts a new file and its content
# @TC        :   TC-SMOKE-FS-01
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_fs_root_writable"
ROOT_FILE=""

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    rm -f /smoke-root-writable.* 2>/dev/null
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    ROOT_FILE=$(mktemp "/smoke-root-writable.XXXXXX" 2>"${TEST_DIR}/mktemp.err")
    mktemp_rc=$?
    printf 'root-writable\n' >"${ROOT_FILE}" 2>>"${TEST_DIR}/mktemp.err"
    write_rc=$?
    content=$(cat "${ROOT_FILE}" 2>/dev/null)

    test "${mktemp_rc}" -eq 0 && test "${write_rc}" -eq 0 && test -f "${ROOT_FILE}" && test "${content}" = "root-writable"
    CHECK_RESULT $? 0 0 "根文件系统应可创建并写入文件, 实际: mktemp_rc=${mktemp_rc} write_rc=${write_rc} file='${ROOT_FILE}' content='${content}' stderr='$(cat "${TEST_DIR}/mktemp.err")'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    test -n "${ROOT_FILE}" && rm -f "${ROOT_FILE}"
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
