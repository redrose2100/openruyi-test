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
# @Desc      :   Discard icmp request
# #############################################

source "$OET_PATH/libs/locallibs/common_lib.sh"

function pre_test() {
    LOG_INFO "Start environmental preparation."
    DNF_INSTALL firewalld
    ensure_ssh_client
    FIREWALLD_START
    LOG_INFO "End of environmental preparation!"
}

function run_test() {
    LOG_INFO "Start executing testcase."
    SSH_CMD "ping $NODE1_IPV4 -c 1" "${NODE2_IPV4}" "${NODE2_PASSWORD}" "${NODE2_USER}"
    CHECK_RESULT $? 0 0 "SSH_CMD \"ping \$NODE1_IPV4 -c 1\" \"\${NODE2_IPV4}\" \"\${NODE2_PASSWORD}\" \"\${NODE2_USER}\" failed: rc=$?"
    sudo firewall-cmd --permanent --add-rich-rule='rule protocol value=icmp drop'
    CHECK_RESULT $? 0 0 "sudo firewall-cmd --permanent --add-rich-rule='rule protocol value=icmp drop' failed: rc=$?"
    sudo firewall-cmd --reload
    CHECK_RESULT $? 0 0 "sudo firewall-cmd --reload failed: rc=$?"
    SSH_CMD "ping $NODE1_IPV4 -c 1" "${NODE2_IPV4}" "${NODE2_PASSWORD}" "${NODE2_USER}"
    CHECK_RESULT $? 0 1
    LOG_INFO "Finish testcase execution."
}

function post_test() {
    LOG_INFO "start environment cleanup."
    sudo firewall-cmd --permanent --remove-rich-rule='rule protocol value=icmp drop'
    sudo firewall-cmd --reload
    DNF_REMOVE "$@"
    LOG_INFO "Finish environment cleanup!"
}
main "$@"
