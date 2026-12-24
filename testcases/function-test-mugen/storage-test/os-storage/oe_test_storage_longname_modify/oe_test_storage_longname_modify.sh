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
# @Author    :   xuchunlin
# @Contact   :   xcl_job@163.com
# @Date      :   2020-04-10
# @License   :   Mulan PSL v2
# @Desc      :   Modify persistent named properties
# ############################################
source "${OET_PATH}"/testcases/function-test-mugen/storage-test/os-storage/common/storage_disk_lib.sh
function pre_test() {
    LOG_INFO "Start environment preparation."
    DNF_INSTALL xfsprogs
    echo -e "n\np\n1\n\n\nw\n" | fdisk /dev/"${local_disk}"
    mkfs.ext2 -F "/dev/${local_disk}1"
    echo -e "n\np\n1\n\n\nt\n82\nw\n" | fdisk /dev/"${local_disk2}"
    mkswap "/dev/${local_disk2}1"
    echo -e "n\np\n1\n\n\nw\n" | fdisk /dev/"${local_disk3}"
    mkfs.xfs -f "/dev/${local_disk3}1"
    LOG_INFO "Environmental preparation is over."
}

# lsblk --fs 的列顺序随 util-linux 版本变化（旧版没有 FSAVAIL/MOUNTPOINTS），
# 按列号取 label/UUID 会错位；-P 输出 NAME="..." LABEL="..." UUID="..." 键值对，
# 与列位置无关。改 label/UUID 后 udev 数据库有延迟，这里轮询到生效为止。
function wait_fs_attr() {
    local dev=$1 attr=$2 expect=$3
    local name i val
    name=$(basename "${dev}")
    val=""
    for i in $(seq 1 10); do
        val=$(lsblk -P -o NAME,LABEL,UUID "${dev}" 2>/dev/null |
            grep -E "^NAME=\"${name}\"" |
            sed -n "s/.*${attr}=\"\([^\"]*\)\".*/\1/p")
        [ "${val}" = "${expect}" ] && return 0
        SLEEP_WAIT 1
    done
    LOG_ERROR "${dev} ${attr} is [${val}], expected [${expect}]"
    return 1
}

function run_test() {
    LOG_INFO "Start executing testcase!"
    lsblk --fs "/dev/${local_disk}1" | grep "${local_disk}1"
    CHECK_RESULT $? 0 0 "Failed to view file system type"
    tune2fs -U 2222d19b-8674-41ab-9856-ac3d15d1195e -L new-label "/dev/${local_disk}1"
    CHECK_RESULT $? 0 0 "Failed to modify the label and uuid of the file system"
    wait_fs_attr "/dev/${local_disk}1" UUID 2222d19b-8674-41ab-9856-ac3d15d1195e
    CHECK_RESULT $? 0 0 "Failed to view the uuid of the file system"
    wait_fs_attr "/dev/${local_disk}1" LABEL new-label
    CHECK_RESULT $? 0 0 "Failed to view the label of the file system"
    lsblk --fs "/dev/${local_disk2}1" | grep "${local_disk2}1"
    CHECK_RESULT $? 0 0 "Failed to view file system type"
    swaplabel --uuid 11114983-9331-4a61-8123-96ac6a817c41 --label new-label "/dev/${local_disk2}1"
    CHECK_RESULT $? 0 0 "Failed to modify the label and uuid of the file system"
    wait_fs_attr "/dev/${local_disk2}1" LABEL new-label
    CHECK_RESULT $? 0 0 "Failed to view the label of the file system"
    wait_fs_attr "/dev/${local_disk2}1" UUID 11114983-9331-4a61-8123-96ac6a817c41
    CHECK_RESULT $? 0 0 "Failed to view the uuid of the file system"
    lsblk --fs "/dev/${local_disk3}1"
    CHECK_RESULT $? 0 0 "Failed to view file system type"
    xfs_admin -U 8888016f-f432-45d9-933b-66f243174bed -L new-label "/dev/${local_disk3}1"
    CHECK_RESULT $? 0 0 "Failed to modify the label and uuid of the file system"
    wait_fs_attr "/dev/${local_disk3}1" LABEL new-label
    CHECK_RESULT $? 0 0 "Failed to view the label of the file system"
    wait_fs_attr "/dev/${local_disk3}1" UUID 8888016f-f432-45d9-933b-66f243174bed
    CHECK_RESULT $? 0 0 "Failed to view the uuid of the file system"
    LOG_INFO "End of testcase execution!"
}

function post_test() {
    LOG_INFO "start environment cleanup."
    echo -e "d\n\nd\n\nd\n\np\nw\n" | fdisk "/dev/${local_disk}"
    echo -e "d\n\nd\n\nd\n\np\nw\n" | fdisk "/dev/${local_disk2}"
    echo -e "d\n\nd\n\nd\n\np\nw\n" | fdisk "/dev/${local_disk3}"
    DNF_REMOVE "$@"
    LOG_INFO "Finish environment cleanup."
}
main "$@"
