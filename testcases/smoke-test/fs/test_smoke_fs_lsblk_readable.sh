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
# @Desc      :   Smoke test: lsblk -P describes the block device tree incl. the root disk
# @TC        :   TC-SMOKE-FS-09
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_fs_lsblk_readable"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    lsblk -P -o NAME,TYPE,SIZE,MOUNTPOINT >"${TEST_DIR}/lsblk.log" 2>"${TEST_DIR}/lsblk.err"
    lsblk_rc=$?
    rows=$(grep -c '^NAME="' "${TEST_DIR}/lsblk.log")
    disks=$(grep -c 'TYPE="disk"' "${TEST_DIR}/lsblk.log")
    root_row=$(grep -c 'MOUNTPOINT="/"' "${TEST_DIR}/lsblk.log")
    fields_bad=$(awk '!/^NAME="/ {print}' "${TEST_DIR}/lsblk.log" | wc -l)

    test "${lsblk_rc}" -eq 0 && test "${rows}" -ge 2 && test "${disks}" -ge 1 && test "${root_row}" -ge 1 && test "${fields_bad}" -eq 0
    CHECK_RESULT $? 0 0 "lsblk 应列出不少于 2 行、至少 1 块磁盘且根挂载点在列, 实际: rc=${lsblk_rc} rows=${rows} disks=${disks} root_rows=${root_row} bad=${fields_bad} output='$(tr '\n' '|' <"${TEST_DIR}/lsblk.log")' stderr='$(cat "${TEST_DIR}/lsblk.err")'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
