#!/usr/bin/bash

# Copyright (c) 2021. Huawei Technologies Co.,Ltd.ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.
####################################
#@Author    	:   Jevons
#@Contact   	:   1557927445@qq.com
#@Date      	:   2021-04-16 11:39:43
#@License   	:   Mulan PSL v2
#@Version   	:   1.0
#@Desc      	:   use -d to audit
#####################################

source "${OET_PATH}"/libs/locallibs/common_lib.sh

function pre_test() {
    LOG_INFO "Start environment preparation."
    DNF_INSTALL "audit"
    LOG_INFO "End of environmental preparation!"
}

function run_test()
{
    LOG_INFO "[case-timing] start $(date +%s) $(date +%FT%T)"
    trap 'LOG_INFO "[case-timing] end $(date +%s) $(date +%FT%T) exit=$?"' EXIT
    LOG_INFO "Diagnostics: cat /proc/cmdline: $(cat /proc/cmdline 2>&1)"
    LOG_INFO "Diagnostics: auditctl -s: $(auditctl -s 2>&1)"
    LOG_INFO "Diagnostics: systemctl status auditd: $(systemctl status auditd --no-pager 2>&1)"
    LOG_INFO "Diagnostics: ls -l /var/log/audit: $(ls -l /var/log/audit 2>&1)"
    LOG_INFO "Start to run test."
    AUDITD_RESTART
    auditctl -D
    CHECK_RESULT $? 0 0 "delete failed"
    auditctl -a always,exit -F arch=b64 -S settimeofday -k time_change
    CHECK_RESULT $? 0 0 "add failed"
    auditctl -l | grep -e "-a always,exit -F arch=b64 -S settimeofday -F key=time_change"
    CHECK_RESULT $? 0 0 "grep failed"
    auditctl -d always,exit -F arch=b64 -S settimeofday -k time_change
    CHECK_RESULT $? 0 0 "delete failed"
    auditctl -l | grep -e "-a always,exit -F arch=b64 -S settimeofday -F key=time_change"
    CHECK_RESULT $? 1 0 "grep delete failed"
    LOG_INFO "End to run test."
}

main "$@"
