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

# systemd-networkd.socket/service 属于子包 systemd-networkd，主包 systemd 只带
# /usr/lib/systemd/systemd-networkd 二进制、不带这两个 unit（2026-12-24 实测
# systemd-261.1-25.2.or：/usr/lib/systemd/system/ 下没有 networkd 的 socket/service）。
# 子包没装上时 restart 只报 "Unit not found"，红的原因指向错的地方；而 DNF_INSTALL
# 对"源里没有这个包"的处理是 exit 255（= skipped），会把缺包记成静默跳过。
# 所以：先看包在不在（不在就判红并带原文），装完再断言产物，产物不可达同样判红。
function _fail_missing_networkd() {
    local reason=$1
    LOG_ERROR "systemd-networkd subpackage is not usable: ${reason}"
    LOG_ERROR "systemd-networkd.socket belongs to the systemd-networkd subpackage; the systemd main package ships the binary but not this unit."
    LOG_ERROR "rpm -q systemd-networkd:"
    rpm -q systemd-networkd 2>&1 | sed 's/^/    /'
    LOG_ERROR "dnf -q info systemd-networkd:"
    dnf -q info systemd-networkd 2>&1 | sed 's/^/    /'
    exit 1
}

# 产物判据：二进制在 PATH 上，或者 systemctl 能读到 unit 文件，任一成立即可。
function _networkd_reachable() {
    command -v systemd-networkd >/dev/null 2>&1 && return 0
    systemctl cat systemd-networkd.socket >/dev/null 2>&1
}

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    if rpm -q systemd-networkd >/dev/null 2>&1 || dnf -q info systemd-networkd >/dev/null 2>&1; then
        DNF_INSTALL systemd-networkd
    else
        _fail_missing_networkd "the package is neither installed nor available in the enabled dnf repositories"
    fi
    _networkd_reachable ||
        _fail_missing_networkd "after installing systemd-networkd, neither the binary nor systemd-networkd.socket is reachable"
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
