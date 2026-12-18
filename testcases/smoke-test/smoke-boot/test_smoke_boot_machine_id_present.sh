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
# @Desc      :   Smoke test: the machine id is initialized as 32 lowercase hex digits
# @TC        :   TC-SMOKE-BOOT-04
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_boot_machine_id_present"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    machine_id=""
    source_file="none"
    for candidate in /etc/machine-id /var/lib/dbus/machine-id; do
        if [ -r "${candidate}" ]; then
            machine_id=$(tr -d '[:space:]' <"${candidate}")
            source_file="${candidate}"
            [ -n "${machine_id}" ] && break
        fi
    done
    printf '%s\n' "${machine_id}" >"${TEST_DIR}/machine_id"

    test "${source_file}" != "none" && grep -qxE '[0-9a-f]{32}' "${TEST_DIR}/machine_id"
    CHECK_RESULT $? 0 0 "machine-id 应为 32 位小写十六进制, 实际: source='${source_file}' value='${machine_id}'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
