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
# @Desc      :   Smoke test: /etc/passwd keeps its 0644 root-owned permissions
# @TC        :   TC-SMOKE-LOG-01
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_log_passwd_perm"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    stat -c '%a %U %G' /etc/passwd >"${TEST_DIR}/stat.log" 2>"${TEST_DIR}/stat.err"
    stat_rc=$?
    mode=$(awk '{print $1}' "${TEST_DIR}/stat.log")
    owner=$(awk '{print $2}' "${TEST_DIR}/stat.log")
    root_entry=$(grep -c '^root:' /etc/passwd)

    test "${stat_rc}" -eq 0 && test "${mode}" = "644" && test "${owner}" = "root" && test "${root_entry}" -eq 1
    CHECK_RESULT $? 0 0 "/etc/passwd 应为 644 且属主 root、含唯一 root 条目, 实际: rc=${stat_rc} mode='${mode}' owner='${owner}' root_entries=${root_entry} stderr='$(cat "${TEST_DIR}/stat.err")'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
