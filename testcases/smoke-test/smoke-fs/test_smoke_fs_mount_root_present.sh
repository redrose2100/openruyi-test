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
# @Desc      :   Smoke test: / is mounted read-write from a known filesystem type
# @TC        :   TC-SMOKE-FS-06
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_fs_mount_root_present"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    findmnt -n -o SOURCE,TARGET,FSTYPE,OPTIONS / >"${TEST_DIR}/mount.log" 2>"${TEST_DIR}/findmnt.err"
    findmnt_rc=$?
    target=$(awk '{print $2}' "${TEST_DIR}/mount.log")
    fstype=$(awk '{print $3}' "${TEST_DIR}/mount.log")
    options=$(awk '{print $4}' "${TEST_DIR}/mount.log")
    rw_count=$(printf '%s\n' "${options}" | tr ',' '\n' | grep -cx 'rw')

    test "${findmnt_rc}" -eq 0 && test "${target}" = "/" && test -n "${fstype}" && test "${rw_count}" -eq 1
    CHECK_RESULT $? 0 0 "/ 应以可写方式挂载且文件系统类型已知, 实际: rc=${findmnt_rc} target='${target}' fstype='${fstype}' options='${options}' stderr='$(cat "${TEST_DIR}/findmnt.err")'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
