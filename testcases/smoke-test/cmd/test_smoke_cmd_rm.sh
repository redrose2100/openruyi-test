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
# @Desc      :   Smoke test: rm -rf removes a populated tree and rm -f tolerates absence
# @TC        :   TC-SMOKE-CMD-05
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_cmd_rm"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}/tree/a/b"
    printf 'x\n' >"${TEST_DIR}/tree/a/b/deep.txt"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    rm -rf "${TEST_DIR}/tree" >"${TEST_DIR}/rm.log" 2>&1
    rm_rc=$?
    rm -f "${TEST_DIR}/never-existed" >>"${TEST_DIR}/rm.log" 2>&1
    force_rc=$?

    test "${rm_rc}" -eq 0 && test "${force_rc}" -eq 0 && test ! -e "${TEST_DIR}/tree"
    CHECK_RESULT $? 0 0 "rm -rf 应删除整棵树且 rm -f 对不存在文件返回 0, 实际: rm_rc=${rm_rc} force_rc=${force_rc} tree_exists=$(test -e "${TEST_DIR}/tree" && echo yes || echo no) log='$(cat "${TEST_DIR}/rm.log")'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
