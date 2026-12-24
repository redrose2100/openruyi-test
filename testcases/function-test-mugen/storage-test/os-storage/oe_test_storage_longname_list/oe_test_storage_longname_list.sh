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
# @Desc      :   List persistent named properties
# ############################################
source "${OET_PATH}"/testcases/function-test-mugen/storage-test/os-storage/common/storage_disk_lib.sh
function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    # pvcreate/pvremove 由 lvm2 提供（仓库 lvm2 含 /usr/bin/pvcreate）。
    DNF_INSTALL lvm2
    LOG_INFO "End to prepare the test environment."
}
function config_params() {
    LOG_INFO "Start loading data!"
    mkfs.ext4 -F /dev/"${local_disk}"
    LOG_INFO "Loading data is complete!"
}

function run_test() {
    LOG_INFO "Start executing testcase!"
    SLEEP_WAIT 2
    lsblk --fs "/dev/${local_disk}" | awk '{if (NR>1){print$NF}}' | grep -E '[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}'
    CHECK_RESULT $? 0 0 "lsblk --fs \"/dev/\${local_disk}\" | awk '{if (NR>1){print\$NF}}' | grep -E '[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}' failed: rc=$?"
    echo -e "n\np\n1\n\n\nw" | fdisk "/dev/${local_disk}"
    CHECK_RESULT $? 0 0 "echo -e \"n\np\n1\n\n\nw\" | fdisk \"/dev/\${local_disk}\" failed: rc=$?"
    mkfs.ext4 -F "/dev/${local_disk}1"
    CHECK_RESULT $? 0 0 "mkfs.ext4 -F \"/dev/\${local_disk}1\" failed: rc=$?"
    lsblk --output +PARTUUID "/dev/${local_disk}1"
    SLEEP_WAIT 2
    lsblk --fs "/dev/${local_disk}1" | awk '{if (NR>1){print$NF}}' | grep -E '[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}'
    CHECK_RESULT $? 0 0 "lsblk --fs \"/dev/\${local_disk}1\" | awk '{if (NR>1){print\$NF}}' | grep -E '[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}' failed: rc=$?"
    if [[ ${NODE1_FRAME} == "riscv64" ]]; then
        # 环境的 PV 已被前置清理移除，这里在测试盘上自建一个 PV，
        # 让 by-id 下的 lvm-pv-uuid 长名条目出现后再断言。
        pvcreate -ff -y "/dev/${local_disk}"
        CHECK_RESULT $? 0 0 "Failed to create the PV expected by the longname assertion"
        file /dev/disk/by-id/* | grep "/dev/disk/by-id/lvm-pv-uuid"
    else
        file /dev/disk/by-id/* | grep "/dev/disk/by-id/dm-name-openeuler"
    fi
    CHECK_RESULT $? 0 0 "the longname entry for the test disk is missing from /dev/disk/by-id: $(file /dev/disk/by-id/* 2>&1 | grep -E 'lvm-pv-uuid|dm-name-openeuler' | head -1)"
    LOG_INFO "End of testcase execution!"
}

function post_test() {
    LOG_INFO "start environment cleanup."
    pvremove -ff -y "/dev/${local_disk}" 2>/dev/null
    echo -e "d\nw" | fdisk "/dev/${local_disk}"
    DNF_REMOVE "$@"
    LOG_INFO "Finish environment cleanup."
}
main "$@"
