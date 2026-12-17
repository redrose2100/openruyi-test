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
#@Date      	:   2021-06-28
#@License   	:   Mulan PSL v2
#@Desc      	:   create md by rw
#####################################
# shellcheck disable=SC1091,SC2068

source ../common_lib/fsio_lib.sh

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
    LOG_INFO "Finish to prepare the database config."
}

function run_test() {
    LOG_INFO "[case-timing] start $(date +%s) $(date +%FT%T)"
    trap 'LOG_INFO "[case-timing] end $(date +%s) $(date +%FT%T) exit=$?"' EXIT
    LOG_INFO "Start to run test."
    if [ "${NODE1_FRAME}" == "riscv64" ]; then
        FS_TYPE="ext3 ext4"
    fi
    for fs in ${FS_TYPE[@]}; do
        clean_scratch_disk "${disk_name}"
        create_equal_partitions "${disk_name}" 2 350
        CHECK_RESULT $? 0 0 "Create equal partitions failed." 1
        # 两个成员等大且显式关闭 bitmap，mdadm 不再读取任何交互提示。
        yes | mdadm -C -v /dev/md0 -l 1 -n 2 --bitmap=none "${disk_name}"1 "${disk_name}"2
        CHECK_RESULT $? 0 0 "Create md failed."
        mdadm -Ds | grep /dev/md0
        CHECK_RESULT $? 0 0 "Check md failed."  
        if [[ "$fs" == "xfs" ]]; then
            mkfs -t "$fs" -f /dev/md0
        else
            yes | mkfs -t "$fs" /dev/md0
        fi
        CHECK_RESULT $? 0 0 "mkfs failed."
        mount /dev/md0 /mnt/test_md -o rw
        CHECK_RESULT $? 0 0 "Mount md failed."
        echo 'test' > /mnt/test_md/testfile
        CHECK_RESULT $? 0 0 "Create file failed."
        grep test /mnt/test_md/testfile 
        CHECK_RESULT $? 0 0 "Read file failed."
        umount /dev/md0
        mdadm --stop /dev/md0
        clean_scratch_disk "${disk_name}"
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

