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
# @Date      :   2022/04/22
# @License   :   Mulan PSL v2
# @Desc      :   Allow new ipv4 ipv6 to connect to http, and use audit to record every minute
# #############################################

source "$OET_PATH/libs/locallibs/common_lib.sh"

function pre_test() {
    LOG_INFO "Start environmental preparation."
    DNF_INSTALL "httpd firewalld audit"
    ensure_ssh_client
    sudo systemctl start httpd
    FIREWALLD_START
    AUDITD_START
    LOG_INFO "End of environmental preparation!"
}

function run_test() {
    LOG_INFO "Start executing testcase."
    SSH_CMD "curl http://$NODE1_IPV4" "${NODE2_IPV4}" "${NODE2_PASSWORD}" "${NODE2_USER}"
    CHECK_RESULT $? 0 1
    sudo firewall-cmd --zone=public --add-service=http
    sudo firewall-cmd --zone=public --add-rich-rule='rule service name=http log limit value=1/m audit accept'
    CHECK_RESULT $? 0 0 "sudo firewall-cmd --zone=public --add-rich-rule='rule service name=http log limit value=1/m audit accept' failed: rc=$?"
    SSH_CMD "curl http://$NODE1_IPV4" "${NODE2_IPV4}" "${NODE2_PASSWORD}" "${NODE2_USER}"
    CHECK_RESULT $? 0 0 "SSH_CMD \"curl http://\$NODE1_IPV4\" \"\${NODE2_IPV4}\" \"\${NODE2_PASSWORD}\" \"\${NODE2_USER}\" failed: rc=$?"
    FIREWALLD_AUDIT_LOG | grep 'type=NETFILTER_PKT msg=audit' | grep "${NODE1_IPV4}"
    CHECK_RESULT $? 0 0 "FIREWALLD_AUDIT_LOG | grep 'type=NETFILTER_PKT msg=audit' | grep \"\${NODE1_IPV4}\" failed: rc=$?"
    LOG_INFO "Finish testcase execution."
}

function post_test() {
    LOG_INFO "start environment cleanup."
    sudo firewall-cmd --zone=public --remove-rich-rule='rule service name=http log limit value=1/m audit accept'
    sudo systemctl stop httpd
    DNF_REMOVE "$@"
    LOG_INFO "Finish environment cleanup!"
}
main "$@"
