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
# @Desc      :   Security test: the clock is actually synchronised (timedatectl NTPSynchronized=yes or chronyc leap status Normal)
# @TC        :   TC-SEC-TSW2-12
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/network/time-sync/time_sync_lib.sh"

EXECUTE_T=120
TEST_DIR="/tmp/sec_time_sync_12_synced"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    sync_state=""
    if command -v timedatectl >/dev/null 2>&1; then
        sync_state=$(timeout 20 timedatectl show -p NTPSynchronized --value 2>/dev/null | tr -d '[:space:]')
    fi
    leap=""
    if command -v chronyc >/dev/null 2>&1; then
        tracking=$(timeout 30 chronyc tracking 2>/dev/null)
        leap=$(printf '%s\n' "${tracking}" | awk -F: '/Leap status/ {gsub(/^[[:space:]]+/, "", $2); print $2; exit}')
        LOG_INFO "chronyc tracking: $(printf '%s' "${tracking}" | tr '\n' '|' | head -c 400)"
    fi
    LOG_INFO "NTPSynchronized='${sync_state:-<empty>}' chrony leap='${leap:-<none>}'"

    result=1
    if [ "${sync_state}" = "yes" ] || [ "${leap}" = "Normal" ]; then
        result=0
    fi
    printf 'object=clock-synchronisation expected=NTPSynchronized-yes|leap-Normal actual_sync=%s actual_leap=%s\n' \
        "${sync_state:-empty}" "${leap:-none}" >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "期望时钟已同步 (NTPSynchronized=yes 或 chrony Leap status=Normal), 实测 sync='${sync_state:-<empty>}' leap='${leap:-<none>}'" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
