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
# @Author    :   aliceye666
# @Contact   :   yezhifen@uniontech.com
# @Date      :   2022-12-16
# @License   :   Mulan PSL v2
# @Desc      :   Command audit ausearch
# ############################################
source "${OET_PATH}"/libs/locallibs/common_lib.sh

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    DNF_INSTALL "audit"
    AUDITD_START
    USER1="audituser${RANDOM}"
    useradd "${USER1}"
    chmod 755 /home/"${USER1}"
    auditctl -w /home/"${USER1}"/testfile -p rwxa -k testfile_audit_"${USER1}"
    auditctl -l
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "[case-timing] start $(date +%s) $(date +%FT%T)"
    trap 'LOG_INFO "[case-timing] end $(date +%s) $(date +%FT%T) exit=$?"' EXIT
    LOG_INFO "Diagnostics: cat /proc/cmdline: $(cat /proc/cmdline 2>&1)"
    LOG_INFO "Diagnostics: auditctl -s: $(auditctl -s 2>&1)"
    LOG_INFO "Diagnostics: systemctl status auditd: $(systemctl status auditd --no-pager 2>&1)"
    LOG_INFO "Diagnostics: ls -l /var/log/audit: $(ls -l /var/log/audit 2>&1)"
    LOG_INFO "start to run test."
    ausearch --format csv > test.csv
    file test.csv |grep -i  "CSV text"
    CHECK_RESULT $? 0 0 "format check fail"
    ausearch -m ADD_USER
    CHECK_RESULT $? 0 0 "AVC check fail"
    uid=$(id -u "${USER1}")
    ausearch -ua "$uid" 2>&1  |grep "no matches"
    CHECK_RESULT $? 0 0 "ua check fail"
    su - "${USER1}" -c "touch /home/'${USER1}'/testfile"
    ausearch -f /home/"${USER1}"/testfile
    CHECK_RESULT $? 0 0 "ausearch -f fail"
    ausearch -k testfile_audit
    CHECK_RESULT $? 0 0 "testfile_audit check fail"
    ausearch -sv yes
    CHECK_RESULT $? 0 0 "sv yes check fail"
    ausearch -sv no
    CHECK_RESULT $? 0 0 "sv no check fail"
    LOG_INFO "End to run test."
}


function post_test() {
    LOG_INFO "start environment cleanup."
    userdel -rf "${USER1}"
    auditctl -D
    rm -rf test.csv
    DNF_REMOVE "$@"
    LOG_INFO "Finish environment cleanup!"
}

main "$@"
