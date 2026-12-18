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
# @Desc      :   Smoke test: ss reports at least one listening TCP socket
# @TC        :   TC-SMOKE-NET-04
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_net_ss_listen"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    ss -lnt >"${TEST_DIR}/listen.log" 2>"${TEST_DIR}/ss.err"
    ss_rc=$?
    listeners=$(grep -c 'LISTEN' "${TEST_DIR}/listen.log")
    header=$(grep -c '^State' "${TEST_DIR}/listen.log")

    test "${ss_rc}" -eq 0 && test "${header}" -eq 1 && test "${listeners}" -ge 1
    CHECK_RESULT $? 0 0 "ss -lnt 应输出表头且至少一个 LISTEN 套接字, 实际: rc=${ss_rc} header=${header} listeners=${listeners} output='$(tr '\n' '|' <"${TEST_DIR}/listen.log")' stderr='$(cat "${TEST_DIR}/ss.err")'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
