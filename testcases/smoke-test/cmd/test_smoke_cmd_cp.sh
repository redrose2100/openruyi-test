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
# @Desc      :   Smoke test: cp -a reproduces a directory tree incl. mode and content
# @TC        :   TC-SMOKE-CMD-03
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_cmd_cp"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}/src/nested"
    printf 'payload\n' >"${TEST_DIR}/src/nested/file.txt"
    printf '#!/bin/sh\n' >"${TEST_DIR}/src/run.sh"
    chmod 750 "${TEST_DIR}/src/run.sh"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    cp -a "${TEST_DIR}/src" "${TEST_DIR}/dst" >"${TEST_DIR}/cp.log" 2>&1
    cp_rc=$?
    src_mode=$(stat -c '%a' "${TEST_DIR}/src/run.sh" 2>/dev/null)
    dst_mode=$(stat -c '%a' "${TEST_DIR}/dst/run.sh" 2>/dev/null)
    src_entries=$(find "${TEST_DIR}/src" | wc -l)
    dst_entries=$(find "${TEST_DIR}/dst" | wc -l)

    test "${cp_rc}" -eq 0 && [ "$(sha256sum <"${TEST_DIR}/src/nested/file.txt")" = "$(sha256sum <"${TEST_DIR}/dst/nested/file.txt")" ] &&
        test "${src_mode}" = "${dst_mode}" && test "${src_entries}" -eq "${dst_entries}"
    CHECK_RESULT $? 0 0 "cp -a 应复制出内容、权限、条目数一致的目录树, 实际: rc=${cp_rc} src_mode='${src_mode}' dst_mode='${dst_mode}' src_entries=${src_entries} dst_entries=${dst_entries} log='$(cat "${TEST_DIR}/cp.log")'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
