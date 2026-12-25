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
# @Date      :   2026-12-26
# @License   :   Mulan PSL v2
# @Desc      :   Smoke test: date reports epoch seconds that advance, and UTC year is self-consistent
# @TC        :   TC-SMOKE-CMD-13
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_cmd_date_epoch"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    e1=$(date +%s 2>"${TEST_DIR}/date.err")
    e1_rc=$?
    sleep 1
    e2=$(date +%s 2>>"${TEST_DIR}/date.err")
    e2_rc=$?
    utc_year=$(date -u +%Y 2>>"${TEST_DIR}/date.err")
    local_year=$(date +%Y 2>>"${TEST_DIR}/date.err")
    # UTC 与本地年份最多相差 1 年（跨年瞬间），差 2 年说明时区或时钟错。
    ydiff=$((local_year - utc_year))
    [ "${ydiff}" -lt 0 ] && ydiff=$((-ydiff))
    delta=$((e2 - e1))

    printf 'e1=%s e2=%s delta=%s utc_year=%s local_year=%s\n' "${e1}" "${e2}" "${delta}" "${utc_year}" "${local_year}" >"${TEST_DIR}/obs.log"

    test "${e1_rc}" -eq 0 && test "${e2_rc}" -eq 0 &&
        printf '%s' "${e1}" | grep -qE '^[0-9]{10}$' &&
        printf '%s' "${e2}" | grep -qE '^[0-9]{10}$' &&
        test "${delta}" -ge 1 && test "${delta}" -le 5 && test "${ydiff}" -le 1
    CHECK_RESULT $? 0 0 "date +%s 应为 10 位数字且两次取值递增 1~5 秒, UTC 与本地年份差不超过 1, 实际: e1_rc=${e1_rc} e2_rc=${e2_rc} $(cat "${TEST_DIR}/obs.log") stderr='$(tr '\n' '|' <"${TEST_DIR}/date.err")'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
