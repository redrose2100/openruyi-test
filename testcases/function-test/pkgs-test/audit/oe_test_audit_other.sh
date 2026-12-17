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
# @Author    :   huyahui
# @Contact   :   huyahui8@163.com
# @Date      :   2022/01/04
# @License   :   Mulan PSL v2
# @Desc      :   Other operating auditd testing services
# #############################################

source "$OET_PATH/libs/locallibs/common_lib.sh"

function pre_test() {
    LOG_INFO "Start environment preparation."
    DNF_INSTALL "audit"
    LOG_INFO "End of environmental preparation!"
}
function run_test() {
    LOG_INFO "[case-timing] start $(date +%s) $(date +%FT%T)"
    trap 'LOG_INFO "[case-timing] end $(date +%s) $(date +%FT%T) exit=$?"' EXIT
    LOG_INFO "Diagnostics: cat /proc/cmdline: $(cat /proc/cmdline 2>&1)"
    LOG_INFO "Diagnostics: auditctl -s: $(auditctl -s 2>&1)"
    LOG_INFO "Diagnostics: systemctl status auditd: $(systemctl status auditd --no-pager 2>&1)"
    LOG_INFO "Diagnostics: ls -l /var/log/audit: $(ls -l /var/log/audit 2>&1)"
    LOG_INFO "Start executing testcase."
    AUDITD_START
    CHECK_RESULT $? 0 0 "Failed to start auditd service"
    AUDITD_STOP
    CHECK_RESULT $? 0 0 "Failed to stop auditd service"
    AUDITD_RESTART
    CHECK_RESULT $? 0 0 "Failed to restart auditd service"
    if ! systemctl reload auditd 2>/dev/null; then
        systemctl show auditd -p CanReload | grep -q "CanReload=no"
    fi
    CHECK_RESULT $? 0 0 "Failed to reload auditd service"
    auditctl --signal rotate
    CHECK_RESULT $? 0 0 "Failed to rotate auditd service"
    auditctl -e 1
    CHECK_RESULT $? 0 0 "Failed to resume auditd service"
    AUDITD_RESTART
    CHECK_RESULT $? 0 0 "Failed to condrestart auditd service"
    systemctl status auditd | grep "Active: active"
    CHECK_RESULT $? 0 0 "Failed to systemctl auditd services with running status"
    LOG_INFO "Finish testcase execution."
}

function post_test() {
    LOG_INFO "start environment cleanup."
    DNF_REMOVE "$@"
    LOG_INFO "Finish environment cleanup!"
}
main "$@"
