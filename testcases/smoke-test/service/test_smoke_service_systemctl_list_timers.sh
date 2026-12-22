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
# @Desc      :   Smoke test: timer units exist and systemctl list-timers reports them
# @TC        :   TC-SMOKE-SERVICE-10
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_service_systemctl_list_timers"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    systemctl list-unit-files --type=timer --no-legend --no-pager >"${TEST_DIR}/timer_units.log" 2>&1
    files_rc=$?
    unit_count=$(grep -cE '\.timer[[:space:]]' "${TEST_DIR}/timer_units.log")

    systemctl list-timers --all --no-legend --no-pager >"${TEST_DIR}/timers.log" 2>&1
    list_rc=$?
    listed=$(grep -cE '\.timer' "${TEST_DIR}/timers.log")

    test "${files_rc}" -eq 0 && test "${list_rc}" -eq 0 && test "${unit_count}" -ge 1 && test "${listed}" -ge 1
    CHECK_RESULT $? 0 0 "应至少有一个 timer 单元并被 list-timers 列出, 实际: unit_files=${unit_count} listed=${listed} files_rc=${files_rc} list_rc=${list_rc}"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
