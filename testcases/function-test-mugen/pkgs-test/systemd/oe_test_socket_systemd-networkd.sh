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
# @Desc      :   Test systemd-networkd.socket restart
# #############################################
# shellcheck disable=SC1091#
source "../common/common_lib.sh"

# restart/start 之后单点观察太短：轮询最多 30 秒（每 2 秒），耗尽才判红，
# 并把 systemctl status 与 journalctl 末 20 行写进失败消息。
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
    DNF_INSTALL systemd-networkd
    # systemd-networkd.socket refuses to listen while its service is already
    # active ("Socket service systemd-networkd.service already active, refusing").
    # This case tests the socket, so stop the service the previous case left up.
    systemctl stop systemd-networkd.service 2>/dev/null || true
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."
    # test_execution 的 restart 阶段只给 15 秒（共享库，不在本用例文件内），
    # 而这个 socket 在 DNF 装完后的首次启动可能更慢。这里按本用例的 30 秒预算
    # 逐步做 restart/stop/start，再复用 test_execution 的其余检查项。
    log_time="$(date '+%Y-%m-%d %T')"
    systemctl restart systemd-networkd.socket
    CHECK_RESULT $? 0 0 "systemd-networkd.socket restart failed"
    wait_unit_state systemd-networkd.socket "Active: active"
    CHECK_RESULT $? 0 0 "systemd-networkd.socket did not become active within 30s after restart; ${UNIT_STATE_EVIDENCE}"
    systemctl stop systemd-networkd.socket
    CHECK_RESULT $? 0 0 "systemd-networkd.socket stop failed"
    wait_unit_state systemd-networkd.socket "Active: inactive"
    CHECK_RESULT $? 0 0 "systemd-networkd.socket did not become inactive within 30s after stop; ${UNIT_STATE_EVIDENCE}"
    systemctl start systemd-networkd.socket
    CHECK_RESULT $? 0 0 "systemd-networkd.socket start failed"
    wait_unit_state systemd-networkd.socket "Active: active"
    CHECK_RESULT $? 0 0 "systemd-networkd.socket did not become active within 30s after start; ${UNIT_STATE_EVIDENCE}"
    _check_unit_result systemd-networkd.socket
    test_enabled systemd-networkd.socket
    check_journal_errors systemd-networkd.socket "${log_time}"
    CHECK_RESULT $? 0 0 "There is an error message for the log of systemd-networkd.socket"
    test_reload systemd-networkd.socket
    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    systemctl stop systemd-networkd.socket
    DNF_REMOVE "$@"
    LOG_INFO "Finish to restore the test environment."
}

main "$@"
