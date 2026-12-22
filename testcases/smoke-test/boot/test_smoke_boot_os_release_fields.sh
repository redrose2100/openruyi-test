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
# @Desc      :   Smoke test: /etc/os-release carries the four mandatory identity fields
# @TC        :   TC-SMOKE-BOOT-01
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_boot_os_release_fields"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    osr="/etc/os-release"
    missing=""
    for key in NAME ID VERSION_ID PRETTY_NAME; do
        value=$(grep -E "^${key}=" "${osr}" 2>/dev/null | head -n 1 | cut -d= -f2- | tr -d '"')
        test -n "${value}" || missing="${missing} ${key}"
    done
    name=$(grep -E '^NAME=' "${osr}" 2>/dev/null | head -n 1 | cut -d= -f2- | tr -d '"')

    test -r "${osr}" && test -z "${missing}"
    CHECK_RESULT $? 0 0 "/etc/os-release NAME/ID/VERSION_ID/PRETTY_NAME 应可读且非空, 实际: 缺失字段='${missing:-none}' NAME='${name}'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
