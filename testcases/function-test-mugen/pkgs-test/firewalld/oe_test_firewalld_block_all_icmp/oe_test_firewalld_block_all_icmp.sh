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
# @Desc      :   Without providing any information, it completely prevents the opening of ICMP requests and ICMP requests
# #############################################

source "$OET_PATH/libs/locallibs/common_lib.sh"
source "$OET_PATH/testcases/function-test-mugen/pkgs-test/firewalld/common/firewalld_reset.sh"

# 预算依据（task 227 / 2026-12-23 日志）：pre_test 里的 firewalld_reset 单独就要
# 14:03:58→14:12:05 ≈ 8 分钟（--get-icmptypes 实测 49 个类型，各一条 permanent remove），
# run_test 每轮 8 条 firewall-cmd（其中 2 条 --runtime-to-permanent）实测约 75 秒：
# 14:12:08 起 21 分钟只推进到 17/49 轮，最后停在一条 --runtime-to-permanent 上被
# 1815s（30m 预算）杀掉，全程有输出、匀速推进，没有任何一条命令挂死。按
# 9（pre）+ 49×1.25（run）+ 9（post 的 reset/reload）≈ 79 分钟估，抬到 90 分钟。
EXECUTE_T="90m"

function pre_test() {
    LOG_INFO "Start environmental preparation."
    DNF_INSTALL "firewalld"
    FIREWALLD_START
    firewalld_reset
    LOG_INFO "End of environmental preparation!"
}

function run_test() {
    LOG_INFO "Start executing testcase."
    icmp_types=$(sudo firewall-cmd --get-icmptypes)
    CHECK_RESULT $? 0 0 "firewall-cmd --get-icmptypes failed"
    [ -n "$icmp_types" ] || CHECK_RESULT 1 0 0 "get icmptypes returned empty"
    for line in $icmp_types; do
        sudo firewall-cmd --permanent --set-target=DROP | grep success
        CHECK_RESULT $?
        sudo firewall-cmd --add-icmp-block-inversion | grep success
        CHECK_RESULT $?
        sudo firewall-cmd --add-icmp-block="${line}" | grep success
        CHECK_RESULT $?
        sudo firewall-cmd --runtime-to-permanent | grep success
        CHECK_RESULT $?
        sudo firewall-cmd --permanent --set-target=default | grep success
        CHECK_RESULT $?
        sudo firewall-cmd --remove-icmp-block-inversion | grep success
        CHECK_RESULT $?
        sudo firewall-cmd --remove-icmp-block="${line}" | grep success
        CHECK_RESULT $?
        sudo firewall-cmd --runtime-to-permanent | grep success
        CHECK_RESULT $?
    done

    LOG_INFO "Finish testcase execution."
}

function post_test() {
    firewalld_reset
    LOG_INFO "start environment cleanup."
    sudo firewall-cmd --reload
    FIREWALLD_START
    LOG_INFO "Finish environment cleanup!"
}

main "$@"
