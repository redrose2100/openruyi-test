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
# @Desc      :   Smoke test: a local user can be created with its home directory
# @TC        :   TC-SMOKE-BOOT-08
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_boot_user_create"
TEST_USER="smoke_boot_u"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    userdel -r "${TEST_USER}" >/dev/null 2>&1
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    useradd -m -s /bin/sh "${TEST_USER}" >"${TEST_DIR}/useradd.log" 2>&1
    add_rc=$?
    passwd_line=$(getent passwd "${TEST_USER}" 2>/dev/null)
    uid=$(printf '%s' "${passwd_line}" | cut -d: -f3)
    home=$(printf '%s' "${passwd_line}" | cut -d: -f6)

    test "${add_rc}" -eq 0 && test -n "${uid}" && test "${uid}" -ne 0 && test -d "${home}"
    CHECK_RESULT $? 0 0 "useradd 应创建非 root 用户并生成家目录, 实际: rc=${add_rc} uid='${uid}' home='${home}' log='$(cat "${TEST_DIR}/useradd.log")'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    userdel -r "${TEST_USER}" >/dev/null 2>&1
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
