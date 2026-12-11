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
# @Date      :   2020-04-28
# @License   :   Mulan PSL v2
# @Desc      :   Crontab related commands test
# ############################################

source ${OET_PATH}/libs/locallibs/common_lib.sh
function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    DNF_INSTALL "cronie"
    systemctl start crond
    CHECK_RESULT $? 0 0 "failed to start crond"
    mkdir -p "$HOME/.cache"
    current_time=$(date "+%Y-%m-%d %H:%M:%S")
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."
    crontab -l 2>&1 | grep 'no crontab' || crontab -r
    CHECK_RESULT $?
    # 原用例先把系统时间拨到 23:59:50 再等 cron 触发；mugen 用墙钟计算超时，
    # 拨钟会让剩余时间变负并被误判 "timed out after 1800 seconds"（见 oe_test_date）。
    # 改为按分钟粒度的任务并轮询等待，最多 130 秒，不动系统时间。
    printf '%s\n' "* * * * * echo 'hello world' >> $HOME/test.txt" > "$HOME/crontab_cmd.cron"
    crontab "$HOME/crontab_cmd.cron"
    CHECK_RESULT $?
    ret=$(crontab -l | wc -l)
    CHECK_RESULT $ret 1
    rm -rf $HOME/test.txt
    for _ in $(seq 1 130); do
        grep -q "hello world" $HOME/test.txt && break
        SLEEP_WAIT 1
    done
    grep "hello world" $HOME/test.txt
    CHECK_RESULT $?
    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    crontab -r
    rm -rf $HOME/test.txt $HOME/crontab_cmd.cron
    LOG_INFO "End to restore the test environment."
}

main "$@"
