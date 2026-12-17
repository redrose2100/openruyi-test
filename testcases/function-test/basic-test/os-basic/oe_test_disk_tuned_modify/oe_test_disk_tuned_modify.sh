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
# @Author    :   Classicriver_jia
# @Contact   :   classicriver_jia@foxmail.com
# @Date      :   2020-4-9
# @License   :   Mulan PSL v2
# @Desc      :   Modify the existing Tunde configuration file
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
function config_params() {
    LOG_INFO "Start to config the test environment."
    old_profile=$(tuned-adm active | awk '{print $4}')
    LOG_INFO "End to config the test environment."
}

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    DNF_INSTALL "tuned python3-dbus-python python-pygobject"
    systemctl enable --now tuned
    test -d /etc/tuned/my-profile_new || mkdir /etc/tuned/my-profile_new
    echo "[main]
summary=General non-specialized tuned profile
[cpu]
governor=conservative
energy_perf_bias=normal
[audio]
timeout=10
[video]
radeon_powersave=dpm-balanced, auto" >/etc/tuned/my-profile_new/tuned.conf
    test -d /etc/tuned/modified-profile || mkdir /etc/tuned/modified-profile
    echo "[main]
include=my-profile_new" >/etc/tuned/modified-profile/tuned.conf
    # tuned 2.26 只从 %{_sysconfdir}/tuned/profiles 读用户 profile
    # (tuned.spec:90)；原来的 `grep 2.24.1` 在 2.26 上不成立。
    test -d /etc/tuned/profiles || mkdir -p /etc/tuned/profiles
    mv -f /etc/tuned/modified-profile /etc/tuned/profiles
    mv -f /etc/tuned/my-profile_new /etc/tuned/profiles
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."
    tuned-adm profile modified-profile
    CHECK_RESULT $?
    tuned-adm active | grep modified-profile
    CHECK_RESULT $?
    tuned-adm verify | grep succeeded
    CHECK_RESULT $?
    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    # 只删本用例建的 profile，保留包自带的 /etc/tuned/profiles 目录。
    rm -rf /etc/tuned/profiles/modified-profile /etc/tuned/profiles/my-profile_new \
        /etc/tuned/modified-profile /etc/tuned/my-profile_new
    tuned-adm profile "$old_profile"
    DNF_REMOVE "$@"
    LOG_INFO "End to restore the test environment."
}

main "$@"
