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
# @Author    :   liujingjing
# @Contact   :   liujingjing25812@163.com
# @Date      :   2022/07/11
# @License   :   Mulan PSL v2
# @Desc      :   Test the basic functions of iptables-save
# ############################################

source "${OET_PATH}"/libs/locallibs/common_lib.sh

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    DNF_INSTALL iptables
    systemctl start iptables
    # 记下改动前的完整规则集，post_test 原样恢复。
    iptables-save >"/tmp/iptables_save_$$.bak"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."
    # nf_tables 后端的 iptables-save 对空表不输出表头；先建一条 filter 规则，
    # 让 filter 表真实存在再断言，而不是假定空规则集也会打印 *filter。
    iptables -t filter -A INPUT -j ACCEPT
    CHECK_RESULT $? 0 0 "failed to add a filter rule so that iptables-save renders the filter table"
    if grep docker /proc/1/cgroup; then
        LOG_INFO "The current environment is Docker."
    else
        iptables-save -t nat 
        CHECK_RESULT $? 0 0 "Incomplete display nat"
        iptables-save -t mangle
        CHECK_RESULT $? 0 0 "Incomplete display mangle"
        iptables-save -t raw 
        CHECK_RESULT $? 0 0 "Incomplete display raw"
        iptables-save -t security
        CHECK_RESULT $? 0 0 "Incomplete display security"
    fi
    iptables-save | grep filter
    CHECK_RESULT $? 0 0 "Incomplete display filter"
    iptables-save -t filter | grep filter
    CHECK_RESULT $? 0 0 "Failed to display filter"
    iptables-save -t filter | grep -E "nat|mangle|raw|security"
    CHECK_RESULT $? 0 1 "Not just filter"
    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    iptables-restore <"/tmp/iptables_save_$$.bak"
    CHECK_RESULT $? 0 0 "failed to restore iptables rules from /tmp/iptables_save_$$.bak"
    # 备份里没有 *filter 段时（原规则集为空），iptables-restore 不会清掉本轮新增的规则，
    # 需要显式删掉这一条，否则环境残留一条 INPUT ACCEPT。
    if ! grep -q '^\*filter' "/tmp/iptables_save_$$.bak"; then
        iptables -t filter -D INPUT -j ACCEPT
        CHECK_RESULT $? 0 0 "failed to remove the filter rule added by this case"
    fi
    rm -f "/tmp/iptables_save_$$.bak"
    DNF_REMOVE "$@"
    LOG_INFO "End to restore the test environment."
}

main "$@"
