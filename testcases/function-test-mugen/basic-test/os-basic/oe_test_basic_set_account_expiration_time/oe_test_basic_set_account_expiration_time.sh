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
# @Author    :   doraemon2020
# @Contact   :   xcl_job@163.com
# @Date      :   2020-04-09
# @License   :   Mulan PSL v2
# @Desc      :   account_expiration time
# ############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    OLD_LANG=$LANG
    export LANG=en_US.UTF-8
    grep -w testuser /etc/passwd || useradd testuser
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."
    if [ "$(id -u)" -ne 0 ]; then
        SUDO=sudo
    else
        SUDO=""
    fi
    grep "testuser" /etc/passwd
    CHECK_RESULT $?
    $SUDO chage -l testuser | grep "Account expires" | grep "never"
    CHECK_RESULT $?
    # Password expiry must be checked before setting an account expiry in the
    # past: chage reports the earlier of the two dates.
    $SUDO chage -d "$(date +%Y-%m-%d)" testuser
    CHECK_RESULT $?
    $SUDO chage -M 4 testuser
    CHECK_RESULT $?
    expire_date=$(date -d"+4 day" "+%b %d, %Y")
    $SUDO chage -l testuser | grep "Password expires" | grep "$expire_date"
    CHECK_RESULT $?
    $SUDO chage -E 2023-03-01 testuser
    CHECK_RESULT $?
    $SUDO chage -l testuser | grep "Account expires" | grep "Mar 01, 2023"
    CHECK_RESULT $?
    usermod -e 2023-04-01 testuser
    CHECK_RESULT $?
    $SUDO chage -l testuser | grep "Account expires" | grep "Apr 01, 2023"
    CHECK_RESULT $?
    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to clean the test environment."
    userdel -rf testuser
    export LANG=${OLD_LANG}
    LOG_INFO "Start to clean the test environment."
}

main "$@"
