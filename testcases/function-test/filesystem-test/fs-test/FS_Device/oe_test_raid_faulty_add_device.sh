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
#@Date      	:   2021-07-01
#@License   	:   Mulan PSL v2
#@Desc      	:   test one of devices on md is faulty
#####################################

source "${OET_PATH}"/libs/locallibs/common_lib.sh
source "${OET_PATH}"/libs/locallibs/disk_select_lib.sh

function config_params() {
    LOG_INFO "Start to prepare the database config."
    disk_name=$(fdisk -l | grep "Disk /dev/" | grep -vE 'loop|mapper' | awk -F ' |:|：' '{print $2}' | awk 'NR==2')
    LOG_INFO "Finish to prepare the database config."
}

function pre_test() {
    LOG_INFO "Start to prepare the database config."
    DNF_INSTALL mdadm
    mkdir -p /mnt/test_md
    clean_scratch_disk "${disk_name}"
    create_equal_partitions "${disk_name}" 3 350 || exit 1
    # 两个成员等大且显式关闭 bitmap，mdadm 不再读取任何交互提示。
    yes | mdadm -C -v /dev/md1 -l 1 -n 2 --bitmap=none "${disk_name}"1 "${disk_name}"2
    CHECK_RESULT $? 0 0 "Create md failed." 1
    yes | mkfs -t ext4 /dev/md1
    mount /dev/md1 /mnt/test_md
    mdadm /dev/md1 -f "${disk_name}"2
    LOG_INFO "Finish to prepare the database config."
}

function run_test() {
    LOG_INFO "[case-timing] start $(date +%s) $(date +%FT%T)"
    trap 'LOG_INFO "[case-timing] end $(date +%s) $(date +%FT%T) exit=$?"' EXIT
    LOG_INFO "Start to run test."
    mdadm -D /dev/md1 | tail -n 1 | grep faulty
    CHECK_RESULT $? 0 0 "Check md status failed."
    umount /dev/md1
    mdadm -r /dev/md1 "${disk_name}"2
    CHECK_RESULT $? 0 0 "Check md status failed."
    mdadm -D /dev/md1 | tail -n 1 | grep remove
    CHECK_RESULT $? 0 0 "Check md infos failed."
    mdadm -a /dev/md1 "${disk_name}"3
    CHECK_RESULT $? 0 0 "Check md status failed."
    mdadm -Dsv > /etc/mdadm.conf
    CHECK_RESULT $? 0 0 "Check md status failed."
    mount /dev/md1 /mnt/test_md
    touch /mnt/test_md/testfile
    CHECK_RESULT $? 0 0 "Write file failed."
    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    umount /dev/md1
    mdadm --stop /dev/md1
    rm -rf /mnt/test_md
    clean_scratch_disk "${disk_name}"
    DNF_REMOVE "$@"
    LOG_INFO "End to restore the test environment."
}

main "$@"

