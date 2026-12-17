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
#@Desc      	:   create md to auto mount when reboot
#####################################
# shellcheck disable=SC1091,SC2068

source ../common_lib/fsio_lib.sh

# 阵列建在 node 2 的测试盘上，公共库的 clean_scratch_disk /
# create_equal_partitions 只能作用于本机，这里用同一套命令在远端执行：
# 停掉残留阵列 -> 清超级块 -> sfdisk 脚本模式建两个等大分区 -> 校验等大。
# 交互式 fdisk 的 heredoc 依赖新版 util-linux 的提示顺序，答错就会得到
# 47.8MiB / 48.7MiB 这种不等大的成员，mdadm 随即以
# "largest drive exceeds size by more than 1%" 中止创建。
# 每个分区 716800 个 512B 扇区（350MiB），起始扇区按等间隔排列。
function prepare_remote_disk() {
    if [ -z "${test_disk}" ]; then
        LOG_ERROR "no usable test disk found on node 1 (got '${test_disk}'), cannot prepare node 2."
        return 1
    fi
    P_SSH_CMD --node 2 --cmd "for md in /dev/md*; do
        [ -b \"\$md\" ] || continue
        mdadm --detail \"\$md\" | grep -q '${test_disk}' && mdadm --stop \"\$md\"
    done
    mdadm --misc --zero-superblock ${test_disk}1 || true
    mdadm --misc --zero-superblock ${test_disk}2 || true
    wipefs -a ${test_disk} || true
    printf 'label: dos\n1: start=2048, size=716800, type=83\n2: start=718848, size=716800, type=83\n' | sfdisk --wipe always ${test_disk} || exit 1
    sleep 2
    [ \"\$(blockdev --getsize64 ${test_disk}1)\" = \"\$(blockdev --getsize64 ${test_disk}2)\" ] || exit 1"
}

# node 2 上的收尾：恢复 fstab、卸载并停掉本盘阵列、清超级块与分区表。
# 与 prepare_remote_disk 一样受 test_disk 为空保护，避免在盘名未知时乱动设备。
function cleanup_remote_disk() {
    if [ -z "${test_disk}" ]; then
        P_SSH_CMD --node 2 --cmd "rm -rf /mnt/test_md"
        return 0
    fi
    P_SSH_CMD --node 2 --cmd "[ -f /etc/fstab.bak ] && mv -f /etc/fstab.bak /etc/fstab
    umount /dev/md0 || true
    umount /dev/md127 || true
    for md in /dev/md*; do
        [ -b \"\$md\" ] || continue
        mdadm --detail \"\$md\" | grep -q '${test_disk}' && mdadm --stop \"\$md\"
    done
    mdadm --misc --zero-superblock ${test_disk}1 || true
    mdadm --misc --zero-superblock ${test_disk}2 || true
    wipefs -a ${test_disk} || true
    rm -rf /mnt/test_md"
}

function pre_test() {
    LOG_INFO "Start to prepare the database config."
    DNF_INSTALL mdadm 2
    test_disk=$(fdisk -l | grep "Disk /dev/" | grep -vE 'loop|mapper' | awk -F ' |:|：' '{print $2}' | awk 'NR==2')
    P_SSH_CMD --node 2 --cmd "mkdir -p /mnt/test_md"
    prepare_remote_disk
    CHECK_RESULT $? 0 0 "Prepare md disk on node 2 failed." 1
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
        P_SSH_CMD --node 2 --cmd "cp /etc/fstab /etc/fstab.bak"
        prepare_remote_disk
        CHECK_RESULT $? 0 0 "Prepare md disk on node 2 failed." 1
        # 两个成员等大且显式关闭 bitmap，mdadm 不再读取任何交互提示。
        P_SSH_CMD --node 2 --cmd "yes | mdadm -C -v /dev/md0 -l 1 -n 2 --bitmap=none ${test_disk}1 ${test_disk}2"
        CHECK_RESULT $? 0 0 "Create md failed."
        P_SSH_CMD --node 2 --cmd "mdadm -Ds | grep /dev/md0"
        CHECK_RESULT $? 0 0 "Check md failed."
        if [[ $fs == "xfs" ]]; then
            P_SSH_CMD --node 2 --cmd "mkfs -t $fs -f /dev/md0"
        else
            P_SSH_CMD --node 2 --cmd "yes | mkfs -t $fs /dev/md0"
        fi
        CHECK_RESULT $? 0 0 "mkfs failed."
        P_SSH_CMD --node 2 --cmd "mount /dev/md0 /mnt/test_md"
        CHECK_RESULT $? 0 0 "Mount md failed."
        md0_uuid=$(P_SSH_CMD --node 2 --cmd "blkid /dev/md0 | awk -F ' ' '{print \$2}'")
        P_SSH_CMD --node 2 --cmd "echo '$md0_uuid /mnt/test_md $fs defaults 0 0' >> /etc/fstab"
        REMOTE_REBOOT 2 60
        P_SSH_CMD --node 2 --cmd "df -iT | grep -E '/dev/md0|/dev/md127'"
        CHECK_RESULT $? 0 0 "Auto mount md when reboot failed."
        cleanup_remote_disk
    done
    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    cleanup_remote_disk
    DNF_REMOVE 2 "$@"
    REMOTE_REBOOT 2 60
    LOG_INFO "End to restore the test environment."
}

main "$@"
