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
# @Date      :   2026-12-26
# @License   :   Mulan PSL v2
# @Desc      :   Smoke test: command -v locates core utilities to an executable path
# @TC        :   TC-SMOKE-CMD-12
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_cmd_which_locate"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    missing=""
    notexec=""
    for c in ls sh cp; do
        p=$(command -v "${c}" 2>>"${TEST_DIR}/which.err")
        if [ -z "${p}" ]; then
            missing="${missing}${c} "
        elif [ ! -x "${p}" ]; then
            notexec="${notexec}${c}=${p} "
        fi
        printf '%s -> %s\n' "${c}" "${p:-<none>}" >>"${TEST_DIR}/which.log"
    done

    test -z "${missing}" && test -z "${notexec}"
    CHECK_RESULT $? 0 0 "command -v 应能定位 ls/sh/cp 到可执行路径, 实际: missing='${missing}' not_executable='${notexec}' 输出='$(tr '\n' '|' <"${TEST_DIR}/which.log")' stderr='$(tr '\n' '|' <"${TEST_DIR}/which.err" 2>/dev/null)'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
