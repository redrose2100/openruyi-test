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
# @Author    :   doraemon2020
# @Contact   :   xcl_job@163.com
# @Date      :   2020-04-09
# @License   :   Mulan PSL v2
# @Desc      :   Reboot test
# ############################################
# shellcheck disable=SC2034,SC2119,SC1091
source "./common_reboot.sh"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    # 下面等 node 2 回线的整段循环已有 900s 硬上限，60m 对 DNF_INSTALL + ssh + post_test
    # 是 4 倍余量；留 150m 只会让卡在某一轮的用例继续占着 runner（202 实测 148.5 分钟）。
    EXECUTE_T="60m"
    # The openRuyi image does not preinstall openssh-clients, and SSH_CMD is implemented
    # through the expect-wrapped ssh, so every call fails with
    # 'couldn't execute "ssh": no such file or directory' when the package is missing.
    DNF_INSTALL "dmidecode openssh-clients"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."
    # 等 node 2 回线的总预算 900s，从进入循环起算，每个等待阶段只能用剩余额度。
    # 202 实测 node2 重启后再没回线，旧的 84 轮 wait 把执行超时烧到 148.5 分钟。
    # 机器数不够该由 MULTINODE 守卫统一判 skip，用例自己不做这种判断；这里能测到
    # “给了 node 2 但重启后它没回来”，那是重启语义坏了，按 failed（exit 1）报。
    node_wait_budget=900
    node_wait_start=$(date +%s)
    repet_num=0
    while [ ${repet_num} -le 50 ]; do
        echo "===========loop ${repet_num}=============="
        remaining=$((node_wait_budget - ($(date +%s) - node_wait_start)))
        if [ ${remaining} -le 0 ]; then
            LOG_ERROR "node2 did not return within 900s after reboot"
            exit 1
        fi
        SSH_CMD "ls" "${NODE2_IPV4}" "${NODE2_PASSWORD}" "${NODE2_USER}"
        CHECK_RESULT $? 0 0 "node2 ${NODE2_IPV4} is not reachable over ssh before the reboot: rc=$?"

        SSH_CMD "reboot" "${NODE2_IPV4}" "${NODE2_PASSWORD}" "${NODE2_USER}"

        # A graceful reboot can take longer than 10s to drop the link, so poll for the
        # node going down instead of using the previous fixed-window
        # "ping -c 10 + grep '0% packet loss'" probe. Both phases are capped by the
        # remaining part of the 900s budget, never by their own fixed window alone.
        remaining=$((node_wait_budget - ($(date +%s) - node_wait_start)))
        [ ${remaining} -gt 0 ] || remaining=1
        WAIT_NODE_DOWN 2 ${remaining}
        CHECK_RESULT $? 0 0 "The execution of the 'reboot' command failed."

        remaining=$((node_wait_budget - ($(date +%s) - node_wait_start)))
        [ ${remaining} -gt 0 ] || remaining=1
        REMOTE_REBOOT_WAIT 2 ${remaining}
        CHECK_RESULT $? 0 0 "node2 ${NODE2_IPV4} did not come back after reboot within the remaining ${remaining}s budget: rc=$?"
        ((repet_num++))
    done
    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    DNF_REMOVE
    rm -rf lossfile
    LOG_INFO "End to restore the test environment."
}

main "$@"
