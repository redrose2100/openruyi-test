#! /usr/bin/bash

# Copyright (c) 2025. Huawei Technologies Co.,Ltd.ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.

# #############################################
# @Author    :   deepin12
# @Contact   :   chenyia@uniontech.com
# @Date      :   2024-03-19
# @License   :   Mulan PSL v2
# @Desc      :   Command test-aulast
# ############################################

source "${OET_PATH}"/libs/locallibs/common_lib.sh

function pre_test() {
    LOG_INFO "Start environment preparation."
    DNF_INSTALL "audit sshpass"
    AUDITD_START
    OLD_LANG="$LANG"
    export LANG=en_US.UTF-8   
    sshpass -p "openEuler12#$" ssh -o StrictHostKeyChecking=no root@localhost "exit" 2>/dev/null
    LOG_INFO "End of environmental preparation!"
}

function run_test() {
    LOG_INFO "[case-timing] start $(date +%s) $(date +%FT%T)"
    trap 'LOG_INFO "[case-timing] end $(date +%s) $(date +%FT%T) exit=$?"' EXIT
    LOG_INFO "Diagnostics: cat /proc/cmdline: $(cat /proc/cmdline 2>&1)"
    LOG_INFO "Diagnostics: auditctl -s: $(auditctl -s 2>&1)"
    LOG_INFO "Diagnostics: systemctl status auditd: $(systemctl status auditd --no-pager 2>&1)"
    LOG_INFO "Diagnostics: ls -l /var/log/audit: $(ls -l /var/log/audit 2>&1)"
    LOG_INFO "Start to run test."
    aulast|grep -q root
    CHECK_RESULT $? 0 0 "failed to print the user login list. Procedure"
    aulast --extract
    CHECK_RESULT $? 0 0 "description failed to generate log files"
    test -f aulast.log
    CHECK_RESULT $? 0 0 "file does not exist"
    aulast -f aulast.log |grep -q root
    CHECK_RESULT $? 0 0 "failed to enter using the file"
    aulast --user root |grep -q root
    CHECK_RESULT $? 0 0 "only the root user fails to be displayed"
    aulast --tty pts/0 || aulast --tty tty1
    CHECK_RESULT $? 0 0 "failed to filter tty login users. Procedure"
    aulast --proof|grep -q ausearch
    CHECK_RESULT $? 0 0 "failed to print the audit event sequence number used to determine a row on the report"
    sshpass -p "wrong_pass" ssh -o StrictHostKeyChecking=no root@localhost "exit" 2>/dev/null
    aulast --bad |grep root
    CHECK_RESULT $? 0 0 "the command bad failed to execute"
    aulast --debug 2>&1 | grep -q root 
    CHECK_RESULT $? 0 0 "the command debug failed to execute"
    aulast --stdin < aulast.log | grep -q root
    CHECK_RESULT $? 0 0 "the command stdin  failed to execute"
    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to clean the test environment."
    rm -rf aulast.log
    export LANG="${OLD_LANG}"
    DNF_REMOVE "$@"
    LOG_INFO "End to clean the test environment."
}

main "$@"


