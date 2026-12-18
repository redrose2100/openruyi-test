#!/usr/bin/bash

# Copyright (c) 2024. Huawei Technologies Co.,Ltd.ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.
####################################
#@Author    	:   wangdi
#@Contact   	:   15710801006@163.com
#@Date      	:   2023-10-25
#@License   	:   Mulan PSL v2
#@Desc      	:   Check open port
#####################################

source "${OET_PATH}"/libs/locallibs/common_lib.sh

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    DNF_INSTALL firewalld
    systemctl start firewalld
    start_rc=$?
    # 只对 start 的 rc 下断言；下面全部是取证，用于一次判清 firewalld 起不来的归属：
    #   import nftables 失败 -> 打包/Requires 缺口（产品候选）
    #   nf_tables 模块不存在  -> 内核配置（环境）
    #   两者都正常            -> 才轮到 firewalld 自身
    LOG_INFO "firewalld start rc=${start_rc}"
    LOG_INFO "rpm: $(rpm -q firewalld python3-firewall 2>&1 | tr '\n' ' ')"
    LOG_INFO "python3 -c 'import nftables': rc=$(python3 -c 'import nftables' >/dev/null 2>&1; echo $?)"
    LOG_INFO "python3 -c 'import dbus, gi': rc=$(python3 -c 'import dbus, gi' >/dev/null 2>&1; echo $?)"
    LOG_INFO "nf_tables modules: $(lsmod 2>/dev/null | grep -E '^nf_tables|^nft_' | tr '\n' ' ')"
    LOG_INFO "systemctl status firewalld: $(systemctl status firewalld --no-pager -l 2>&1 | tr '\n' '|')"
    LOG_INFO "journalctl firewalld: $(journalctl -u firewalld -n 30 --no-pager 2>&1 | tr '\n' '|')"
    CHECK_RESULT "${start_rc}" 0 0 "firewalld failed to start (rc=${start_rc}), see the diagnostics above"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "[case-timing] start $(date +%s) $(date +%FT%T)"
    trap 'LOG_INFO "[case-timing] end $(date +%s) $(date +%FT%T) exit=$?"' EXIT
    LOG_INFO "Start to run test."
    firewall-cmd --add-port=80/tcp --permanent
    CHECK_RESULT $? 0 0 "Open port 8080 failed."
    firewall-cmd --reload
    firewall-cmd --query-port=80/tcp | grep "yes"
    CHECK_RESULT $? 0 0 "Check port 8080 status open failed."
    firewall-cmd --remove-port=80/tcp --permanent
    CHECK_RESULT $? 0 0 "Close port 8080 failed."
    firewall-cmd --reload
    firewall-cmd --query-port=80/tcp | grep "no"
    CHECK_RESULT $? 0 0 "Check port 8080 status closed failed."
    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "start environment cleanup."
    DNF_REMOVE "$@"
    LOG_INFO "Finish environment cleanup!"
}

main "$@"
