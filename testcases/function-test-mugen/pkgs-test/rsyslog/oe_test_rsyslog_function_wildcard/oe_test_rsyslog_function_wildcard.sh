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
# @Author    :   wangshan
# @Contact   :   wangshan@163.com
# @Date      :   2020-08-03
# @License   :   Mulan PSL v2
# @Desc      :   Use of wildcards to filter logs
# ############################################

source "${OET_PATH}"/libs/locallibs/common_lib.sh

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    DNF_INSTALL "rsyslog inetutils selinux-tools iptables-nft"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."
    LOG_INFO "Diagnostics: getenforce: $(getenforce 2>&1)"
    LOG_INFO "Diagnostics: ls -d /sys/fs/selinux: $(ls -d /sys/fs/selinux 2>&1)"
    LOG_INFO "Diagnostics: cmdline selinux: $(cat /proc/cmdline 2>&1 | grep -o "selinux=[^ ]*" 2>&1)"
    LOG_INFO "Diagnostics: rsyslogd -N1: $(rsyslogd -N1 2>&1)"
    LOG_INFO "Diagnostics: journalctl -u rsyslog -n 50: $(journalctl -u rsyslog -n 50 --no-pager 2>&1)"
    if [ -f /etc/rsyslog.d/test.conf ]; then
        LOG_INFO "Diagnostics: cat /etc/rsyslog.d/test.conf: $(cat /etc/rsyslog.d/test.conf 2>&1)"
    fi
    LOG_INFO "Diagnostics: ls -l /var/log/test: $(ls -l /var/log/test 2>&1)"
    LOG_INFO "Diagnostics: grep rsyslog.d /etc/rsyslog.conf: $(grep -n "rsyslog.d" /etc/rsyslog.conf 2>&1)"
    LOG_INFO "Diagnostics: rpm -q rsyslog libselinux-utils iptables: $(rpm -q rsyslog libselinux-utils iptables 2>&1)"
    echo "mail.=info  /var/log/test" >/etc/rsyslog.d/test.conf
    systemctl restart rsyslog
    CHECK_RESULT $? 0 0 "systemctl restart rsyslog failed: rc=$?"
    time=$(date +%s%N | cut -c 9-13)
    logger -t mail -p mail.info "mailinfo$time"
    SLEEP_WAIT 3
    grep "mail\[" /var/log/test | grep "mailinfo$time"
    CHECK_RESULT $? 0 0 "grep \"mail\[\" /var/log/test | grep \"mailinfo\$time\" failed: rc=$?"
    echo "new.!info  /var/log/test" >/etc/rsyslog.d/test.conf
    systemctl restart rsyslog
    CHECK_RESULT $? 0 0 "systemctl restart rsyslog failed: rc=$?"
    time=$(date +%s%N | cut -c 9-13)
    logger -t new -p new.info "mailinfo$time"
    SLEEP_WAIT 3
    grep "newinfo$time" /var/log/test
    CHECK_RESULT $? 0 1
    echo "lpr.error,news.info  /var/log/test" >/etc/rsyslog.d/test.conf
    systemctl restart rsyslog
    CHECK_RESULT $? 0 0 "systemctl restart rsyslog failed: rc=$?"
    time=$(date +%s%N | cut -c 9-13)
    logger -t lpr -p lpr.error "lprerror$time"
    logger -t mail -p mail.info "mailinfo$time"
    SLEEP_WAIT 3
    # 原模式把空格写进了正则（"mail\\[ " / " lpr\\["），只能匹配到带空格的片段
    grep -E "(mail|lpr)\[" /var/log/test | grep -E "(mailinfo|lprerror)$time"
    CHECK_RESULT $? 0 0 "grep -E \"(mail|lpr)\[\" /var/log/test | grep -E \"(mailinfo|lprerror)\$time\" failed: rc=$?"
    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf /var/log/test /etc/rsyslog.d/test.conf
    systemctl restart rsyslog
    LOG_INFO "End to restore the test environment."
}
main "$@"
