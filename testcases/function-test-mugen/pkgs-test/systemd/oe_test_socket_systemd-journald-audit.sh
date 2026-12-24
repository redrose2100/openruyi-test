#!/usr/bin/bash

# Copyright (c) 2022. Huawei Technologies Co.,Ltd.ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.

# #############################################
# @Author    :   zengcongwei
# @Contact   :   735811396@qq.com
# @Date      :   2020/12/29
# @License   :   Mulan PSL v2
# @Desc      :   Test systemd-journald-audit.socket restart
# #############################################
# shellcheck disable=SC1091
source "../common/common_lib.sh"

# restart/start 之后只等 5 秒观察一次太短：改成轮询最多 30 秒（每 2 秒），
# 轮询耗尽才判红，并把 systemctl status 与 journalctl 末 20 行写进失败消息。
# 证据放进 UNIT_STATE_EVIDENCE，只有断言失败时 CHECK_RESULT 才打印它。
function wait_unit_state() {
    local unit=$1
    local expect_frag=$2
    local waited=0
    UNIT_STATE_EVIDENCE=""
    while [ "${waited}" -lt 30 ]; do
        if systemctl status "${unit}" 2>&1 | grep -q "${expect_frag}"; then
            [ "${waited}" -gt 0 ] && LOG_INFO "${unit} reached '${expect_frag}' after ${waited}s"
            return 0
        fi
        sleep 2
        waited=$((waited + 2))
    done
    UNIT_STATE_EVIDENCE="status=$(systemctl status "${unit}" --no-pager 2>&1 | tr '\n' '|') journal=$(journalctl -u "${unit}" --no-pager -n 20 2>&1 | tr '\n' '|')"
    return 1
}

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    DNF_INSTALL "systemd"
    systemctl stop systemd-journald-audit.socket
    systemctl stop systemd-journald.socket
    systemctl stop systemd-journald-dev-log.socket
    systemctl stop systemd-journald.service
    log_time=$(date '+%Y-%m-%d %T')
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."
    systemctl restart systemd-journald-audit.socket
    CHECK_RESULT $? 0 0 "systemd-journald-audit.socket restart failed"
    wait_unit_state systemd-journald-audit.socket "Active: active"
    CHECK_RESULT $? 0 0 "systemd-journald-audit.socket did not become active within 30s after restart; ${UNIT_STATE_EVIDENCE}"
    systemctl stop systemd-journald-audit.socket
    CHECK_RESULT $? 0 0 "systemd-journald-audit.socket stop failed"
    wait_unit_state systemd-journald-audit.socket "Active: inactive"
    CHECK_RESULT $? 0 0 "systemd-journald-audit.socket did not become inactive within 30s after stop; ${UNIT_STATE_EVIDENCE}"
    systemctl stop systemd-journald-audit.socket
    systemctl stop systemd-journald.socket
    systemctl stop systemd-journald-dev-log.socket
    systemctl stop systemd-journald.service
    systemctl start systemd-journald-audit.socket
    CHECK_RESULT $? 0 0 "systemd-journald-audit.socket start failed"
    wait_unit_state systemd-journald-audit.socket "Active: active"
    CHECK_RESULT $? 0 0 "systemd-journald-audit.socket did not become active within 30s after start; ${UNIT_STATE_EVIDENCE}"
    test_enabled systemd-journald-audit.socket
    journalctl --since "${log_time}" -u systemd-journald-audit.socket | grep -i "fail\|error" | grep -v -i "DEBUG\|INFO\|WARNING"
    CHECK_RESULT $? 0 1 "There is an error message for the log of systemd-journald-audit.socket"
    test_reload systemd-journald-audit.socket
    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    systemctl start systemd-journald-audit.socket
    systemctl start systemd-journald.socket
    systemctl start systemd-journald-dev-log.socket
    systemctl start systemd-journald.service
    systemctl stop systemd-journald-audit.socket
    LOG_INFO "End to restore the test environment."
}

main "$@"
