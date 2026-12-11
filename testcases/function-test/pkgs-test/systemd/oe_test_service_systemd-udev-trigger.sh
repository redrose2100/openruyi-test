#!/usr/bin/bash

# Copyright (c) 2022. Huawei Technologies Co.,Ltd.ALL rights reserved.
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
# @Desc      :   Test systemd-udev-trigger.service restart
# #############################################

source "../common/common_lib.sh"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    DNF_INSTALL "systemd"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start testing..."
    systemctl status systemd-udev-trigger.service | grep "Active: active (exited)"
    CHECK_RESULT $? 0 0 "There is an error for the status of systemd-udev-trigger.service"
    systemctl restart systemd-udev-trigger.service
    CHECK_RESULT $? 0 0 "restart systemd-udev-trigger.service failed"
    systemctl status systemd-udev-trigger.service | grep "Active: active (exited)"
    CHECK_RESULT $? 0 0 "unexpected state after restarting systemd-udev-trigger.service"
    systemctl stop systemd-udev-trigger.service
    CHECK_RESULT $? 0 0 "stop systemd-udev-trigger.service failed"
    systemctl status systemd-udev-trigger.service | grep "Active: inactive (dead)"
    CHECK_RESULT $? 0 0 "unexpected state after stopping systemd-udev-trigger.service"
    systemctl start systemd-udev-trigger.service
    CHECK_RESULT $? 0 0 "start systemd-udev-trigger.service failed"
    systemctl status systemd-udev-trigger.service | grep "Active: active (exited)"
    CHECK_RESULT $? 0 0 "unexpected state after starting systemd-udev-trigger.service"
    test_reload systemd-udev-trigger.service
    LOG_INFO "Finish test!"
}

main "$@"
