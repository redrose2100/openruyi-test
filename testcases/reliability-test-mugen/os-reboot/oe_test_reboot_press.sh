#!/usr/bin/bash

# Copyright (c) 2025. Huawei Technologies Co.,Ltd.ALL rights reserved.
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
# @Date      :   2025/06/27
# @License   :   Mulan PSL v2
# @Desc      :   Pressure restart
# #############################################

# shellcheck disable=SC1091
source "./common_reboot.sh"

# 预算依据（task 227 / 2026-12-23 日志）：pre_test 的 100 GiB dd（count=100000000 × 1024B）
# 在 node2 上 17:46:16→18:11:54 实测 25.6 分钟；run_test 还要 WAIT_NODE_UP 120s、
# SLEEP_WAIT 30、REMOTE_REBOOT_WAIT 120s，post_test 再删这 100 GiB。默认 30 分钟在
# pre_test 之后只剩 4 分钟，连第一次可达性判定都等不完。抬到 90 分钟。
EXECUTE_T="90m"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    # 100 GiB 的 dd 在 node2 侧没有任何上限：远端加 2400s 超时，超时则 dd 返回非 0，
    # 后面的 df 断言判红，不会把用例挂到框架 1815s 被杀。
    P_SSH_CMD --node 2 --cmd "timeout 2400 dd if=/dev/zero of=/root/file bs=1024 count=100000000"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."
    WAIT_NODE_UP 2 120
    CHECK_RESULT $? 0 0 "Node 2 was not reachable before the reboot was issued."
    P_SSH_CMD --node 2 --cmd "df -h | grep '100%'"
    CHECK_RESULT $? 0 0 "The execution of the 'df -h' command failed."
    P_SSH_CMD --node 2 --cmd "sudo systemctl reboot"
    CHECK_RESULT $? 0 0 "The execution of the 'reboot' command failed."
    SLEEP_WAIT 30
    REMOTE_REBOOT_WAIT 2 120
    CHECK_RESULT $? 0 0 "The attempt to wait for the startup execution failed."
    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    P_SSH_CMD --node 2 --cmd "timeout 600 rm -rf /root/file"
    LOG_INFO "End to restore the test environment."
}

main "$@"
