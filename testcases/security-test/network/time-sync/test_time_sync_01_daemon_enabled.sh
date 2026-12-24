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
# @Desc      :   Security test: a time synchronisation daemon (chronyd or systemd-timesyncd) is enabled at boot
# @TC        :   TC-SEC-TSW2-01
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/network/time-sync/time_sync_lib.sh"

EXECUTE_T=150
TEST_DIR="/tmp/sec_time_sync_01_daemon"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    chrony_state=$(timeout 20 systemctl is-enabled chronyd 2>/dev/null | head -n 1 | tr -d '[:space:]')
    timesync_state=$(timeout 20 systemctl is-enabled systemd-timesyncd 2>/dev/null | head -n 1 | tr -d '[:space:]')
    chrony_installed=1
    tsw2_have_chrony && chrony_installed=0
    LOG_INFO "chronyd is-enabled='${chrony_state:-<empty>}' (installed=$((1 - chrony_installed))); systemd-timesyncd is-enabled='${timesync_state:-<empty>}'"

    result=1
    if [ "${chrony_state}" = "enabled" ] || [ "${timesync_state}" = "enabled" ]; then
        result=0
    fi
    printf 'object=time-sync-daemon expected=chronyd|timesyncd-enabled actual_chrony=%s actual_timesyncd=%s chrony_installed=%s\n' \
        "${chrony_state:-empty}" "${timesync_state:-empty}" "$((1 - chrony_installed))" >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "期望 chronyd 或 systemd-timesyncd 开机自启, 实测 chronyd='${chrony_state:-<empty>}' timesyncd='${timesync_state:-<empty>}'; chrony 已安装=$((1 - chrony_installed)); dnf list --available chrony 原文: $(timeout 120 dnf list --available chrony 2>&1 | tr '\n' ' ' | head -c 300)" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
