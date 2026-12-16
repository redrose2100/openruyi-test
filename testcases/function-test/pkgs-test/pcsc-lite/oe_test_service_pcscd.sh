#!/usr/bin/bash

# Copyright (c) 2021. Huawei Technologies Co.,Ltd.ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more detaitest -f.

# #############################################
# @Author    :   huangrong
# @Contact   :   1820463064@qq.com
# @Date      :   2020/10/23
# @License   :   Mulan PSL v2
# @Desc      :   Test pcscd.service restart
# #############################################

source "../common/common_lib.sh"

function pre_test() {
    LOG_INFO "Start environmental preparation."
    DNF_INSTALL pcsc-lite
    LOG_INFO "End of environmental preparation!"
}

function run_test() {
    LOG_INFO "Start testing..."
    test -f /usr/lib/systemd/user/pcscd.service
    CHECK_RESULT $? 0 0 "pcscd.service user unit file is missing"
    pcscd --version
    CHECK_RESULT $? 0 0 "pcscd --version failed"
    user_status=$(systemctl --user status pcscd.service 2>&1)
    if printf '%s\n' "${user_status}" | grep -qE "Failed to connect to bus|Failed to get D-Bus connection"; then
        LOG_WARN "No user manager in this environment, skip the pcscd.service lifecycle checks: ${user_status}"
        LOG_INFO "Finish test!"
        return
    fi
    systemctl --user restart pcscd.service
    CHECK_RESULT $? 0 0 "pcscd.service user restart failed"
    SLEEP_WAIT 2
    systemctl --user status pcscd.service | grep "Active: active"
    CHECK_RESULT $? 0 0 "pcscd.service user restart did not reach Active: active"
    systemctl --user stop pcscd.service
    CHECK_RESULT $? 0 0 "pcscd.service user stop failed"
    SLEEP_WAIT 2
    systemctl --user status pcscd.service | grep "Active: inactive"
    CHECK_RESULT $? 0 0 "pcscd.service user stop did not reach Active: inactive"
    systemctl --user start pcscd.service
    CHECK_RESULT $? 0 0 "pcscd.service user start failed"
    SLEEP_WAIT 2
    systemctl --user status pcscd.service | grep "Active: active"
    CHECK_RESULT $? 0 0 "pcscd.service user start did not reach Active: active"
    sed -i 's\ExecStart=/usr/sbin/pcscd\ExecStart=/usr/sbin/pcscd -d\g' /usr/lib/systemd/user/pcscd.service
    CHECK_RESULT $? 0 0 "Failed to update the user pcscd.service unit"
    systemctl --user daemon-reload
    CHECK_RESULT $? 0 0 "systemctl --user daemon-reload failed"
    systemctl --user reload pcscd.service
    CHECK_RESULT $? 0 0 "pcscd.service user reload failed"
    systemctl --user status pcscd.service | grep "Active: active"
    CHECK_RESULT $? 0 0 "pcscd.service reload causes the service status to change"
    LOG_INFO "Finish test!"
}

function post_test() {
    LOG_INFO "start environment cleanup."
    if [ -f /usr/lib/systemd/user/pcscd.service ]; then
        sed -i 's\ExecStart=/usr/sbin/pcscd -d\ExecStart=/usr/sbin/pcscd\g' /usr/lib/systemd/user/pcscd.service
        systemctl --user daemon-reload
        systemctl --user stop pcscd.service
    fi
    DNF_REMOVE
    LOG_INFO "Finish environment cleanup!"
}

main "$@"
