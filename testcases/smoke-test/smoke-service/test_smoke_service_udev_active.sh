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
# @Desc      :   Smoke test: systemd-udevd runs and has populated /dev
# @TC        :   TC-SMOKE-SERVICE-07
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_service_udev_active"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    state=$(systemctl is-active systemd-udevd.service 2>"${TEST_DIR}/active.err")
    pids=$(proc_pids_by_name systemd-udevd | wc -l)
    dev_count=$(find /dev -maxdepth 1 -type c 2>/dev/null | wc -l)

    test "${state}" = "active" && test "${pids}" -ge 1 && test "${dev_count}" -ge 5
    CHECK_RESULT $? 0 0 "systemd-udevd 应 active 且存在进程、/dev 已有字符设备, 实际: state='${state}' pids=${pids} chardevs=${dev_count} stderr='$(cat "${TEST_DIR}/active.err")'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
