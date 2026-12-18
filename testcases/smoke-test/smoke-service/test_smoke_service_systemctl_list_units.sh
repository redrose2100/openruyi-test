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
# @Desc      :   Smoke test: systemctl list-units returns a well formed unit table
# @TC        :   TC-SMOKE-SERVICE-09
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_service_systemctl_list_units"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    systemctl list-units --type=service --no-legend --no-pager >"${TEST_DIR}/units.log" 2>&1
    list_rc=$?
    total=$(grep -c . "${TEST_DIR}/units.log")
    named=$(awk '$1 ~ /\.service$/ {count++} END {print count + 0}' "${TEST_DIR}/units.log")

    test "${list_rc}" -eq 0 && test "${total}" -ge 10 && test "${named}" -eq "${total}"
    CHECK_RESULT $? 0 0 "service 列表中每行应以 .service 单元名开头且不少于 10 行, 实际: list_rc=${list_rc} total=${total} named=${named} sample='$(head -n 3 "${TEST_DIR}/units.log" | tr '\n' '|')'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
