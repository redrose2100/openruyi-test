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
# @Date      :   2026-12-24
# @License   :   Mulan PSL v2
# @Desc      :   Security test: journals are stored persistently under a machine-id directory in /var/log/journal (survive reboot)
# @TC        :   TC-SEC-LTW2-05
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/audit/log-tamper-w2/log_tamper_w2_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/sec_log_tamper_w2_05_persistent"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    machine_id=$(timeout 10 cat /etc/machine-id 2>/dev/null | tr -d '[:space:]')
    LOG_INFO "machine-id='${machine_id:-<unreadable>}'"
    dirs=""
    if [ -d /var/log/journal ]; then
        dirs=$(find /var/log/journal -mindepth 1 -maxdepth 1 -type d 2>/dev/null | head -n 5 | tr '\n' ' ')
    fi
    matched=0
    if [ -n "${machine_id}" ] && [ -d "/var/log/journal/${machine_id}" ]; then
        matched=1
    fi
    LOG_INFO "/var/log/journal 下的机器目录: '${dirs:-<none>}', 命中 machine-id: ${matched}"

    result=1
    if [ "${matched}" -eq 1 ]; then
        result=0
    fi
    printf 'object=journal-persistence expected=/var/log/journal/<machine-id> exists actual_machine_id=%s dirs=%s\n' \
        "${machine_id:-unreadable}" "${dirs:-none}" >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "期望存在持久化日志目录 /var/log/journal/<machine-id> (machine-id='${machine_id:-<unreadable>}'), 实测目录: '${dirs:-<none>}'" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
