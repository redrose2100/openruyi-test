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
# @Desc      :   Test sshd.socket restart
# #############################################

source "$OET_PATH/testcases/function-test-mugen/pkgs-test/common/common_lib.sh"

function pre_test() {
    LOG_INFO "Start environmental preparation."
    systemctl stop sshd.service  
    if systemctl is-active --quiet sshd.service; then
    systemctl stop sshd.service
    flag=1
    fi  
    LOG_INFO "End of environmental preparation!"
}

function run_test() {
    LOG_INFO "Start to run test."
    test_execution sshd.socket
    test_reload sshd.socket
    LOG_INFO "End of the test."
}

function post_test() {
    LOG_INFO "start environment cleanup."
    if [ "$flag" -eq 1 ]; then
    systemctl start sshd
    fi
    LOG_INFO "Finish environment cleanup!"
}

main "$@"
