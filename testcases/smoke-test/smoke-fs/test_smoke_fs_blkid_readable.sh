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
# @Desc      :   Smoke test: blkid identifies at least one block device with a filesystem
# @TC        :   TC-SMOKE-FS-08
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_fs_blkid_readable"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    blkid >"${TEST_DIR}/blkid.log" 2>"${TEST_DIR}/blkid.err"
    blkid_rc=$?
    devices=$(grep -c '^/dev/' "${TEST_DIR}/blkid.log")
    typed=$(grep -c 'TYPE="' "${TEST_DIR}/blkid.log")
    uuid_devices=$(grep -c 'UUID="' "${TEST_DIR}/blkid.log")

    test "${blkid_rc}" -eq 0 && test "${devices}" -ge 1 && test "${typed}" -ge 1 && test "${typed}" -le "${devices}" && test "${uuid_devices}" -ge 1
    CHECK_RESULT $? 0 0 "blkid 应识别至少一个带 TYPE 与 UUID 的文件系统, 实际: rc=${blkid_rc} devices=${devices} typed=${typed} with_uuid=${uuid_devices} output='$(tr '\n' '|' <"${TEST_DIR}/blkid.log")' stderr='$(cat "${TEST_DIR}/blkid.err")'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
