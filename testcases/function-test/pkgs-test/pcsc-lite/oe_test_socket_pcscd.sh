#!/usr/bin/bash

# Copyright (c) 2021. Huawei Technologies Co.,Ltd.ALL rights reserved.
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
# @Desc      :   Test pcscd.socket restart
# #############################################

source "../common/common_lib.sh"

function pre_test() {
    LOG_INFO "Start environmental preparation."
    DNF_INSTALL pcsc-lite
    LOG_INFO "End of environmental preparation!"
}

function run_test() {
    LOG_INFO "Start to run test."
    test -f /usr/lib/systemd/user/pcscd.socket
    CHECK_RESULT $? 0 0 "pcscd.socket user unit file is missing"
    pcscd --version
    CHECK_RESULT $? 0 0 "pcscd --version failed"
    user_status=$(systemctl --user status pcscd.socket 2>&1)
    if printf '%s\n' "${user_status}" | grep -qE "Failed to connect to bus|Failed to get D-Bus connection"; then
        LOG_WARN "No user manager in this environment, skip the pcscd.socket lifecycle checks: ${user_status}"
        LOG_INFO "End of the test."
        return
    fi
    systemctl --user restart pcscd.socket
    CHECK_RESULT $? 0 0 "pcscd.socket user restart failed"
    SLEEP_WAIT 2
    systemctl --user status pcscd.socket | grep "Active: active"
    CHECK_RESULT $? 0 0 "pcscd.socket user restart did not reach Active: active"
    systemctl --user stop pcscd.socket
    CHECK_RESULT $? 0 0 "pcscd.socket user stop failed"
    SLEEP_WAIT 2
    systemctl --user status pcscd.socket | grep "Active: inactive"
    CHECK_RESULT $? 0 0 "pcscd.socket user stop did not reach Active: inactive"
    systemctl --user start pcscd.socket
    CHECK_RESULT $? 0 0 "pcscd.socket user start failed"
    SLEEP_WAIT 2
    systemctl --user status pcscd.socket | grep "Active: active"
    CHECK_RESULT $? 0 0 "pcscd.socket user start did not reach Active: active"
    LOG_INFO "End of the test."
}

function post_test() {
    LOG_INFO "start environment cleanup."
    if [ -f /usr/lib/systemd/user/pcscd.socket ]; then
        systemctl --user stop pcscd.socket
    fi
    DNF_REMOVE
    LOG_INFO "Finish environment cleanup!"
}

main "$@"
