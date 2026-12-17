#!/usr/bin/bash

# Copyright (c) 2023. Huawei Technologies Co.,Ltd.ALL rights reserved.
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
# @Date      :   2022/04/19
# @License   :   Mulan PSL v2
# @Desc      :   Basic information of test system
# ############################################
# shellcheck disable=SC1090

source "${OET_PATH}"/libs/locallibs/common_lib.sh

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    command -v free >/dev/null 2>&1 || DNF_INSTALL "procps"
    OLD_LANG=$LANG
    export LANG=en_US.UTF-8
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."
    free | grep -i mem -A 1 | grep -i swap
    CHECK_RESULT $? 0 0 "Failed command: free"
    lscpu | grep -iE "Arch|cpu"
    CHECK_RESULT $? 0 0 "Failed command: lscpu"
    fdisk -l | grep -iE "disk|dev"
    CHECK_RESULT $? 0 0 "Failed command: fdisk"
    # 只校验 /etc/os-release 中存在 NAME 与 VERSION 标识字段，不绑定具体发行版名称。
    # 原实现硬编码 grep openEuler，在 openRuyi 等其它 openEuler 系发行版上必然失败
    # （本例 NAME="openRuyi Creek" / ID="openruyi"），属脚本可移植性缺陷。
    grep -qE "^NAME=" /etc/os-release
    CHECK_RESULT $? 0 0 "/etc/os-release file view failed: no NAME field"
    grep -qE "^(VERSION|VERSION_ID)=" /etc/os-release
    CHECK_RESULT $? 0 0 "/etc/os-release file view failed: no VERSION field"
    if ! grep docker /proc/1/cgroup; then
        timedatectl set-timezone Asia/Shanghai
	old_zone=$(timedatectl | grep "Time zone" | awk '{print $3}')
        timedatectl | grep "$(date | awk '{print$1}')"
        CHECK_RESULT $? 0 0 "Failed command: timedatectl"
        timedatectl list-timezones | grep Tokyo
        CHECK_RESULT $? 0 0 "Time zone information display failed"
        timedatectl | grep Tokyo
        CHECK_RESULT $? 1 0 "The time zone is Tokyo"
        timedatectl set-timezone Asia/Tokyo
        CHECK_RESULT $? 0 0 "Failed to set time zone"
        timedatectl | grep Tokyo
        CHECK_RESULT $? 0 0 "The time zone isn't Tokyo"
        timedatectl set-timezone "$old_zone"
        CHECK_RESULT $? 0 0 "Failed to recover time zone"
        localectl status | grep -i "System Locale"
        CHECK_RESULT $? 0 0 "The system language does not belong to us"
        localectl list-locales | grep zh
        CHECK_RESULT $? 0 0 "The system language does not contain Chinese"
        localectl set-locale LANG=zh_CN.utf8
        CHECK_RESULT $? 0 0 "Failed to set Chinese"
        localectl status | grep zh_CN.utf8
        CHECK_RESULT $? 0 0 "The system language isn't Chinese"
        localectl set-locale LANG=en_US.UTF-8
        CHECK_RESULT $? 0 0 "Failed to set English"
        localectl status | grep en_US.UTF-8
        CHECK_RESULT $? 0 0 "The system language isn't English"
    fi
    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    export LANG=${OLD_LANG}
    LOG_INFO "End to restore the test environment."
}

main "$@"
