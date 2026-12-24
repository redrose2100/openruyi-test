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
# @Author    :   Classicriver_jia
# @Contact   :   classicriver_jia@foxmail.com
# @Date      :   2020-4-9
# @License   :   Mulan PSL v2
# @Desc      :   Optimizing power consumption using the powertop2tuned utility
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    DNF_INSTALL "powertop tuned tuned-utils tuned-utils-systemtap python3-dbus-python python-pygobject"
    old_profile=$(tuned-adm active | awk '{print $4}')
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."
    powertop2tuned new_profile_name --force
    CHECK_RESULT $? 0 0 "powertop2tuned new_profile_name --force failed: rc=$?"
    if rpm -qa tuned | grep 2.24.1; then
        test -d /etc/tuned/profiles || mkdir -p /etc/tuned/profiles
        mv -f /etc/tuned/new_profile_name /etc/tuned/profiles
    fi
    tuned-adm profile new_profile_name
    CHECK_RESULT $? 0 0 "tuned-adm profile new_profile_name failed: rc=$?"
    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    if rpm -qa tuned | grep 2.24.1; then
        rm -rf /etc/tuned/profiles
    else
        rm -rf /etc/tuned/new_profile_name
    fi
    tuned-adm profile "$old_profile"
    DNF_REMOVE "$@"
    LOG_INFO "End to restore the test environment."
}

main "$@"
