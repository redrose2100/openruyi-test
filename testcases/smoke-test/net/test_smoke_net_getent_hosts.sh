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
# @Desc      :   Smoke test: getent resolves localhost and /etc/hosts stays well formed
# @TC        :   TC-SMOKE-NET-08
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/smoke-test/smoke-net/common/net_common.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_net_getent_hosts"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    getent hosts localhost >"${TEST_DIR}/localhost.lookup" 2>"${TEST_DIR}/getent.err"
    getent_rc=$?
    loopback=$(loopback_hits "${TEST_DIR}/localhost.lookup")
    hosts_entries=$(grep -vE '^[[:space:]]*(#|$)' /etc/hosts | wc -l)
    malformed=$(awk '!/^[[:space:]]*#/ && NF > 0 && NF < 2 {print}' /etc/hosts | wc -l)

    test "${getent_rc}" -eq 0 && test "${loopback}" -ge 1 && test "${hosts_entries}" -ge 1 && test "${malformed}" -eq 0
    CHECK_RESULT $? 0 0 "getent hosts localhost 应解析到回环地址(127.0.0.0/8 或 ::1) 且 /etc/hosts 每行至少两列, 实际: rc=${getent_rc} loopback=${loopback} entries=${hosts_entries} malformed=${malformed} lookup='$(tr '\n' '|' <"${TEST_DIR}/localhost.lookup")' stderr='$(cat "${TEST_DIR}/getent.err")'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
