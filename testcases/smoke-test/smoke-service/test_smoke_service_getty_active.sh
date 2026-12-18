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
# @Desc      :   Smoke test: a getty (console or serial) is active for login
# @TC        :   TC-SMOKE-SERVICE-08
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_service_getty_active"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    systemctl list-units --state=active --no-legend --no-pager >"${TEST_DIR}/active_units.log" 2>&1
    list_rc=$?
    getty_units=$(grep -E '(^|[[:space:]])(serial-)?getty@' "${TEST_DIR}/active_units.log")
    getty_count=$(printf '%s' "${getty_units}" | grep -c .)

    test "${list_rc}" -eq 0 && test "${getty_count}" -ge 1
    CHECK_RESULT $? 0 0 "应至少有一个 getty 单元处于 active, 实际: count=${getty_count} units='$(printf '%s' "${getty_units}" | tr '\n' '|')' list_rc=${list_rc}"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
