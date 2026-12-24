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
# @Desc      :   Security test: the RTC is configured in UTC, not local time (timedatectl LocalRTC=no and /etc/adjtime says UTC)
# @TC        :   TC-SEC-TSW2-11
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/network/time-sync/time_sync_lib.sh"

EXECUTE_T=90
TEST_DIR="/tmp/sec_time_sync_11_rtc_utc"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    if ! command -v timedatectl >/dev/null 2>&1; then
        LOG_ERROR "前置缺失: timedatectl 不可用 (期望 systemd 提供)"
        exit 1
    fi
    local_rtc=$(timeout 20 timedatectl show -p LocalRTC --value 2>/dev/null | tr -d '[:space:]')
    adjtime_last=$(awk 'NF {v=$0} END {print v}' /etc/adjtime 2>/dev/null | tr -d '[:space:]')
    LOG_INFO "timedatectl LocalRTC='${local_rtc:-<empty>}' /etc/adjtime 末行='${adjtime_last:-<missing>}'"

    rtc_ok=1
    [ "${local_rtc}" = "no" ] && rtc_ok=0
    adj_ok=1
    [ "${adjtime_last}" = "UTC" ] && adj_ok=0

    result=1
    if [ "${rtc_ok}" -eq 0 ] && [ "${adj_ok}" -eq 0 ]; then
        result=0
    fi
    printf 'object=rtc-utc expected=LocalRTC=no+adjtime=UTC actual_rtc=%s actual_adjtime=%s\n' \
        "${local_rtc:-empty}" "${adjtime_last:-missing}" >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "期望 RTC 使用 UTC (LocalRTC=no 且 /etc/adjtime 末行 UTC), 实测 LocalRTC='${local_rtc:-<empty>}' adjtime='${adjtime_last:-<missing>}'" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
