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
# @Author    :   xuchunlin
# @Contact   :   xcl_job@163.com
# @Date      :   2020-04-10
# @License   :   Mulan PSL v2
# @Desc      :   Create RAID1
# ############################################
# shellcheck disable=SC1091,SC2154

source ../common/storage_disk_lib.sh

function pre_test() {
    LOG_INFO "Start environment preparation."
    DNF_INSTALL mdadm
    LOG_INFO "Environmental preparation is over."
}

function run_test() {
    LOG_INFO "Start executing testcase!"
    # 显式关闭 bitmap 并统一回答所有提示，避免依赖 heredoc 里 y 的数量与提示顺序。
    yes | mdadm --create --auto=yes /dev/md0 --level=1 --raid-device=4 --bitmap=none /dev/"${local_disk}" /dev/"${local_disk1}" /dev/"${local_disk2}" /dev/"${local_disk3}"
    CHECK_RESULT $?
    lsblk | grep -c md0 | grep 4
    mdadm --detail /dev/md0 | grep "Raid Device" | awk -F ':' '{print$2}' | grep 4
    CHECK_RESULT $?
    mdadm --stop /dev/md0
    CHECK_RESULT $?

    mdadm --misc --zero-superblock /dev/"${local_disk}" /dev/"${local_disk1}" /dev/"${local_disk2}" /dev/"${local_disk3}"
    lsblk | grep md0
    CHECK_RESULT $? 1
    LOG_INFO "End of testcase execution!"
}

function post_test() {
    LOG_INFO "start environment cleanup."
    mkfs.ext4 -F "${local_disk}"
    SLEEP_WAIT 2
    mkfs.ext4 -F "${local_disk1}"
    SLEEP_WAIT 2
    mkfs.ext4 -F "${local_disk2}"
    SLEEP_WAIT 2
    mkfs.ext4 -F "${local_disk3}"
    SLEEP_WAIT 2
    DNF_REMOVE "$@"
    LOG_INFO "Finish environment cleanup."
}

main "$@"
