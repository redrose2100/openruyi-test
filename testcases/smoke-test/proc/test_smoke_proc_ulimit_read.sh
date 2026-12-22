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
# @Desc      :   Smoke test: ulimit reports positive soft limits within the hard limits
# @TC        :   TC-SMOKE-PROC-05
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_proc_ulimit_read"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    soft_nofile=$(ulimit -Sn 2>"${TEST_DIR}/ulimit.err")
    hard_nofile=$(ulimit -Hn 2>>"${TEST_DIR}/ulimit.err")
    soft_nproc=$(ulimit -Su 2>>"${TEST_DIR}/ulimit.err")
    ulimit_rc=$?

    test "${ulimit_rc}" -eq 0 && test "${soft_nofile}" -gt 0 2>/dev/null && test "${soft_nproc}" -gt 0 2>/dev/null &&
        test "${soft_nofile}" -le "${hard_nofile}" 2>/dev/null
    CHECK_RESULT $? 0 0 "ulimit 打开文件数与进程数应为正且软限制不超过硬限制, 实际: rc=${ulimit_rc} soft_nofile='${soft_nofile}' hard_nofile='${hard_nofile}' soft_nproc='${soft_nproc}' stderr='$(cat "${TEST_DIR}/ulimit.err")'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
