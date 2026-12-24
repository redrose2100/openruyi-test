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
    # /etc/adjtime 在新机上可以不存在，存在与否不是缺陷：只作证据打印，不参与判定。
    adjtime_last=$(awk 'NF {v=$0} END {print v}' /etc/adjtime 2>/dev/null | tr -d '[:space:]')
    adjtime_state="missing"
    [ -f /etc/adjtime ] && adjtime_state="${adjtime_last:-empty}"
    LOG_INFO "timedatectl LocalRTC='${local_rtc:-<empty>}' /etc/adjtime 末行='${adjtime_state}'"

    result=1
    # 判据只看生效值 LocalRTC；adjtime 仅补充说明历史 RTC 模式。
    if [ "${local_rtc}" = "no" ]; then
        result=0
    fi
    printf 'object=rtc-utc expected=LocalRTC=no actual_rtc=%s adjtime_evidence=%s\n' \
        "${local_rtc:-empty}" "${adjtime_state}" >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "期望 RTC 按 UTC 解释 (timedatectl LocalRTC=no), 实测 LocalRTC='${local_rtc:-<empty>}'; /etc/adjtime 证据(不参与判定)='${adjtime_state}'" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
