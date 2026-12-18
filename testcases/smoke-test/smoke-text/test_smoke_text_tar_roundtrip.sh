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
# @Desc      :   Smoke test: a tar archive round-trips a locally built tree
# @TC        :   TC-SMOKE-TEXT-07
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_text_tar_roundtrip"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}/src/sub"
    printf 'alpha payload\n' >"${TEST_DIR}/src/alpha.txt"
    printf 'beta payload\n' >"${TEST_DIR}/src/sub/beta.txt"
    ln -s alpha.txt "${TEST_DIR}/src/link.txt"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    tar -cf "${TEST_DIR}/tree.tar" -C "${TEST_DIR}/src" . >"${TEST_DIR}/tar.log" 2>&1
    create_rc=$?
    mkdir -p "${TEST_DIR}/dst"
    tar -xf "${TEST_DIR}/tree.tar" -C "${TEST_DIR}/dst" >>"${TEST_DIR}/tar.log" 2>&1
    extract_rc=$?
    src_entries=$(find "${TEST_DIR}/src" | wc -l)
    dst_entries=$(find "${TEST_DIR}/dst" | wc -l)
    listing=$(tar -tf "${TEST_DIR}/tree.tar" | wc -l)

    test "${create_rc}" -eq 0 && test "${extract_rc}" -eq 0 && test "${src_entries}" -eq "${dst_entries}" &&
        test "${listing}" -eq "${src_entries}" && [ "$(sha256sum <"${TEST_DIR}/src/sub/beta.txt")" = "$(sha256sum <"${TEST_DIR}/dst/sub/beta.txt")" ] &&
        test "$(readlink "${TEST_DIR}/dst/link.txt")" = "alpha.txt"
    CHECK_RESULT $? 0 0 "tar 打包解包后应保持条目数、内容与符号链接, 实际: create_rc=${create_rc} extract_rc=${extract_rc} src_entries=${src_entries} dst_entries=${dst_entries} listing=${listing} log='$(cat "${TEST_DIR}/tar.log")'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
