#!/usr/bin/bash

# Copyright (c) 2026. openRuyi contributors. ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY, OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.

# #############################################
# @Author    :   openruyi-autotest
# @Contact   :   openruyi@osssc.ac.cn
# @Date      :   2026-12-21
# @License   :   Mulan PSL v2
# @Desc      :   File permission: /etc/crontab is mode 0600 when present; an absent file is a failure
# @TC        :   TC-SEC-FP-08
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60

TEST_DIR="/tmp/sec_file_permission_08_crontab_mode"
TARGET_PATH="/etc/crontab"
EXPECTED_MODE="0600"
EXPECTED_MODE_NUM=$((8#0600))

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    # 前置缺失时的原文证据：rpm 的 rc+输出、ls -l 的原文（不存在也保留 No such file or directory）。
    cron_q_out=$(timeout 20 rpm -q cron 2>&1)
    cron_q_rc=$?
    cronie_q_out=$(timeout 20 rpm -q cronie 2>&1)
    cronie_q_rc=$?
    crontab_ls=$(timeout 10 ls -l "${TARGET_PATH}" 2>&1)
    cron_evidence="rpm -q cron rc=${cron_q_rc} output=$(printf '%s' "${cron_q_out}" | tr '\n' '|'); rpm -q cronie rc=${cronie_q_rc} output=$(printf '%s' "${cronie_q_out}" | tr '\n' '|'); ls -l ${TARGET_PATH}: $(printf '%s' "${crontab_ls}" | tr '\n' '|')"
    LOG_INFO "前置原文: ${cron_evidence}"

    if [ ! -e "${TARGET_PATH}" ]; then
        LOG_ERROR "absent: ${TARGET_PATH} does not exist; expected mode ${EXPECTED_MODE} when the cron package is installed; ${cron_evidence}"
        exit 1
    fi

    mode=$(timeout 10 stat -c '%a' "${TARGET_PATH}" 2>"${TEST_DIR}/stat.err")
    stat_rc=$?
    if [ "${stat_rc}" -ne 0 ]; then
        LOG_ERROR "Precondition failed: cannot stat ${TARGET_PATH} (rc=${stat_rc}): $(timeout 10 cat "${TEST_DIR}/stat.err"); ${cron_evidence}"
        exit 1
    fi

    mode_num=$((8#${mode}))
    printf 'object=%s expected=%s actual=%s\n' "${TARGET_PATH}" "${EXPECTED_MODE}" "${mode}" >"${TEST_DIR}/evidence.log"
    [ "${mode_num}" -eq "${EXPECTED_MODE_NUM}" ]
    result=$?
    if [ "${result}" -ne 0 ]; then
        timeout 10 cat "${TEST_DIR}/evidence.log"
    fi
    CHECK_RESULT "${result}" 0 0 "object=${TARGET_PATH} expected mode ${EXPECTED_MODE} actual mode ${mode}; ${cron_evidence}" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
