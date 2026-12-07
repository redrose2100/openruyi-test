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
# @Date      :   2020-4-10
# @License   :   Mulan PSL v2
# @Desc      :   Mount through fast device and installation point
# #############################################
# shellcheck disable=SC1091,SC2154

source ../common/storage_disk_lib.sh

function pre_test() {
    LOG_INFO "Start environment preparation."
    DNF_INSTALL "xfsprogs"
    check_free_disk
    # fdisk 交互顺序：n -> 分区类型(p) -> 分区号(回车默认1) -> 起始扇区(回车) -> 末扇区(+500M) -> w。
    # 原输入多了一个 p，会被当作“分区号”，触发一次 Value out of range。
    printf 'n\np\n\n\n+500M\nw\n' | fdisk /dev/"${local_disk}"
    # 分区写盘后内核设备节点要等 udev 刷新；原脚本在 mkfs 之后才 settle，
    # 导致 mkfs.xfs 报 /dev/vdb1: No such file or directory。
    partprobe /dev/"${local_disk}" >/dev/null 2>&1 || true
    for _i in $(seq 1 30); do
        [ -b /dev/"${local_disk}"1 ] && break
        udevadm settle
        SLEEP_WAIT 1
    done
    test -b /dev/"${local_disk}"1
    CHECK_RESULT $? 0 0 "/dev/${local_disk}1 was not created after fdisk"
    mkfs.xfs -f /dev/"${local_disk}"1
    CHECK_RESULT $?
    mkdir /tmp/data
    cp /etc/fstab /etc/fstab.bak
    LOG_INFO "Environmental preparation is over."
}

function run_test() {
    LOG_INFO "Start executing testcase."
    echo "/dev/${local_disk}1 /tmp/data xfs defaults 0 0" >>/etc/fstab
    CHECK_RESULT $?
    mount /tmp/data
    CHECK_RESULT $?
    df -h | grep '/tmp/data'
    CHECK_RESULT $?
    umount /tmp/data
    mount /dev/"${local_disk}"1
    df -h | grep '/tmp/data'
    CHECK_RESULT $?
    umount /tmp/data
    LOG_INFO "End of testcase execution."
}

function post_test() {
    LOG_INFO "start environment cleanup."
    rm -rf /tmp/data
    mv /etc/fstab.bak /etc/fstab -f
    echo "d

w" | fdisk /dev/"${local_disk}"
    DNF_REMOVE "$@"
    LOG_INFO "Finish environment cleanup."
}

main "$@"
