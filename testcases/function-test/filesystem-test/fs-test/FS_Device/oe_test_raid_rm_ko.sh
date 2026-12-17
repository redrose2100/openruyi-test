#!/usr/bin/bash

# Copyright (c) 2022. Huawei Technologies Co.,Ltd.ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.
####################################
#@Author    	:   @meitingli
#@Contact   	:   bubble_mt@outlook.com
#@Date      	:   2021-06-29
#@License   	:   Mulan PSL v2
#@Desc      	:   Add and remove mode for md
#####################################
# shellcheck disable=SC1090

source "${OET_PATH}"/libs/locallibs/common_lib.sh
source "${OET_PATH}"/libs/locallibs/disk_select_lib.sh

function config_params() {
    LOG_INFO "Start to prepare the database config."
    free_disk=$(lsblk | grep disk | awk '{print $1}' | tail -n 1)
    disk_name="/dev/"$free_disk
    # 原来的 find 按架构后缀匹配 /usr/lib/modules 里的文件，取不到版本目录，
    # 得到空串 -> insmod /usr/lib/modules//kernel/...（173 日志原文）。
    kernel_version=$(uname -r)
    LOG_INFO "Finish to prepare the database config."
}

function pre_test() {
    LOG_INFO "Start to prepare the database config."
    DNF_INSTALL mdadm
    mkdir -p /mnt/test_md
    clean_scratch_disk "${disk_name}"
    create_equal_partitions "${disk_name}" 2 350 || exit 1
    LOG_INFO "Finish to prepare the database config."
}

function run_test() {
    LOG_INFO "[case-timing] start $(date +%s) $(date +%FT%T)"
    trap 'LOG_INFO "[case-timing] end $(date +%s) $(date +%FT%T) exit=$?"' EXIT
    LOG_INFO "Start to run test."
    for i in {1..50}; do
        if lsmod | grep -w raid1; then
            rmmod raid1
            CHECK_RESULT $? 0 0 "Remove mode failed."
        fi
        insmod /usr/lib/modules/"${kernel_version}"/kernel/drivers/md/raid1.ko*
        CHECK_RESULT $? 0 0 "Add mode failed."
        # 两个成员等大且显式关闭 bitmap，mdadm 不再读取任何交互提示。
        yes | mdadm -C -v /dev/md0 -l 1 -n 2 --bitmap=none "${disk_name}"1 "${disk_name}"2
        CHECK_RESULT $? 0 0 "Create md failed." 1
        yes | mkfs -t ext4 /dev/md0
        mount /dev/md0 /mnt/test_md
        echo "$i" >/mnt/test_md/testfile"$i"
        CHECK_RESULT $? 0 0 "Write file failed."
        grep "$i" /mnt/test_md/testfile"$i"
        CHECK_RESULT $? 0 0 "Read file failed."
        umount /dev/md0
        mdadm --stop /dev/md0
    done

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf /mnt/test_md
    clean_scratch_disk "${disk_name}"
    DNF_REMOVE "$@"
    LOG_INFO "End to restore the test environment."
}

main "$@"
