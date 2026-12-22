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
# @Desc      :   Smoke test: ln shares one inode for a hard link and resolves a symlink
# @TC        :   TC-SMOKE-CMD-07
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_cmd_ln"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    printf 'hard-link-payload\n' >"${TEST_DIR}/original.txt"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    ln "${TEST_DIR}/original.txt" "${TEST_DIR}/hardlink.txt" >"${TEST_DIR}/ln.log" 2>&1
    hard_rc=$?
    ln -s "${TEST_DIR}/original.txt" "${TEST_DIR}/symlink.txt" >>"${TEST_DIR}/ln.log" 2>&1
    soft_rc=$?
    original_inode=$(stat -c '%i' "${TEST_DIR}/original.txt" 2>/dev/null)
    hard_inode=$(stat -c '%i' "${TEST_DIR}/hardlink.txt" 2>/dev/null)
    link_count=$(stat -c '%h' "${TEST_DIR}/original.txt" 2>/dev/null)
    target=$(readlink "${TEST_DIR}/symlink.txt" 2>/dev/null)

    test "${hard_rc}" -eq 0 && test "${soft_rc}" -eq 0 && test "${original_inode}" = "${hard_inode}" &&
        test "${link_count}" -ge 2 && test "${target}" = "${TEST_DIR}/original.txt" && test -f "${TEST_DIR}/symlink.txt"
    CHECK_RESULT $? 0 0 "硬链接应同 inode、软链接应指向原文件, 实际: hard_rc=${hard_rc} soft_rc=${soft_rc} inode='${original_inode}'/'${hard_inode}' nlink=${link_count} target='${target}'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
