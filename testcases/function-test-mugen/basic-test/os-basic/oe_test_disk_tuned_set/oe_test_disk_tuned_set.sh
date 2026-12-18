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
# @Desc      :   Setting up the disk scheduler using Tuned(For physical machines only)
# #############################################
# shellcheck disable=SC2119
source "${OET_PATH}/testcases/function-test-mugen/basic-test/os-basic/common/disk_lib.sh"
function config_params() {
    LOG_INFO "Start to config the test environment."
    local_disk=""
    check_free_disk
    LOG_INFO "Start to config the test environment."
}
function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    DNF_INSTALL "tuned dmidecode python3-dbus-python python-pygobject"
    if [[ "${NODE1_MACHINE}"x == "kvm"x ]]; then
        LOG_WARN "physical machine required (NODE1_MACHINE=${NODE1_MACHINE}), skipped"
        exit 255
    fi
    systemctl enable --now tuned
    mkdir -p /etc/tuned/my-profile_new
    echo "[main]
summary=General non-specialized tuned profile
[cpu]
governor=conservative
energy_perf_bias=normal
[audio]
timeout=10
[video]
radeon_powersave=dpm-balanced, auto" >/etc/tuned/my-profile_new/tuned.conf
    old_profile=$(tuned-adm active | awk '{print $4}')
    mkdir /etc/tuned/my-profile
    ID_WWN=$(udevadm info --query=property --name=/dev/"${local_disk}" | grep WWN=)
    echo "[main]
include=my-profile_new
[disk]
devices_udev_regex=$ID_WWN
elevator=mq-deadline" >/etc/tuned/my-profile/tuned.conf
    # tuned 2.26 只从 %{_sysconfdir}/tuned/profiles 读用户 profile
    # (tuned.spec:90)；原来的 `grep 2.24.1` 在 2.26 上不成立。
    test -d /etc/tuned/profiles || mkdir -p /etc/tuned/profiles
    mv -f /etc/tuned/my-profile_new /etc/tuned/profiles
    mv -f /etc/tuned/my-profile /etc/tuned/profiles
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."    
    tuned-adm profile my-profile
    CHECK_RESULT $?
    tuned-adm active | grep "my-profile"
    CHECK_RESULT $?
    tuned-adm verify | grep "succeeded"
    CHECK_RESULT $?
    awk -F '[' '{print$2}' /sys/block/"${local_disk}"/queue/scheduler | awk -F ']' '{print$1}' | grep mq-deadline
    CHECK_RESULT $?
    tuned-adm profile "$old_profile"
    CHECK_RESULT $?
    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    # profile 在 pre_test 已移到 /etc/tuned/profiles，两处都清。
    rm -rf /etc/tuned/profiles/my-profile /etc/tuned/profiles/my-profile_new \
        /etc/tuned/my-profile /etc/tuned/my-profile_new
    DNF_REMOVE
    LOG_INFO "End to restore the test environment."
}

main "$@"
