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
# @Date      :   2020-04-27
# @License   :   Mulan PSL v2
# @Desc      :   Use the timedatectl command to set the time
# ############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    DNF_INSTALL "chrony"
    time=$(date "+%Y-%m-%d %H:%M:%S")
    timedatectl set-ntp no
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."
    timedatectl | grep "Local time"
    CHECK_RESULT $?
    timedatectl set-ntp yes
    CHECK_RESULT $?
    SLEEP_WAIT 5
    timedatectl | grep "NTP service"
    CHECK_RESULT $?
    timedatectl set-ntp no
    SLEEP_WAIT 5
    # mugen 用墙钟计算用例已运行时长，大幅前跳（如 +1 day、固定 15:00）
    # 会让剩余时间变负并直接判 "timed out after 1800 seconds"（同 oe_test_date）。
    # 这里改用 -90 秒的小偏移验证 set-time，验证后立即恢复原时间。
    target_time=$(date -d "-90 seconds" "+%Y-%m-%d %H:%M:%S")
    timedatectl set-time "$target_time"
    CHECK_RESULT $? 0 0 "timedatectl set-time failed"
    target_epoch=$(date -d "$target_time" +%s)
    now_epoch=$(date +%s)
    delta=$((now_epoch > target_epoch ? now_epoch - target_epoch : target_epoch - now_epoch))
    test "$delta" -le 5
    CHECK_RESULT $? 0 0 "timedatectl set-time did not take effect (delta=${delta}s)"
    timedatectl set-time "$time"
    CHECK_RESULT $? 0 0 "restore system time failed"
    ret=$(timedatectl list-timezones | grep -c Asia)
    CHECK_RESULT "$ret" 0 1
    timedatectl set-timezone Asia/Shanghai
    timedatectl | grep "Asia\/Shanghai"
    CHECK_RESULT $?
    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timedatectl set-timezone Asia/Shanghai
    timedatectl set-ntp yes
    date -s "$time"
    hwclock -w
    DNF_REMOVE "$@"
    LOG_INFO "End to restore the test environment."
}

main "$@"
