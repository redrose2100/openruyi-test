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
# @Desc      :   Read write when NFS share is full
# #############################################

source ${OET_PATH}/libs/locallibs/common_lib.sh
function config_params() {
    LOG_INFO "Start loading data!"
    # 在 node2 上取盘：后面的 mkfs.ext4 -F / mount 都是通过 SSH_CMD 在 node2 执行。
    # 旧实现用本机（node1）的 lsblk 顺序取盘，两台机器的盘名/盘序不一定一致，
    # 会把 node2 上不相干的盘（包括系统盘）格式化掉。
    # TEST_DISK 2 会走远端枚举，并已把 node2 的系统盘排除在候选之外。
    remote_disk=$(TEST_DISK 2 | awk '{print $1}')
    if [ -z "${remote_disk}" ]; then
        LOG_ERROR "no usable test disk found on node2, skip testcase to protect the OS."
        exit 255
    fi
    LOG_INFO "Loading data is complete!"
}

function pre_test() {
    LOG_INFO "Diagnostics: systemctl list-unit-files | grep -E firewalld|smb|nfs|rpc-rquotad: $(systemctl list-unit-files 2>&1 | grep -E "firewalld|smb|nfs|rpc-rquotad" 2>&1)"
    DNF_INSTALL "openssh-clients firewalld iptables-legacy nfs-kernel-server rpcbind"
    LOG_INFO "Start environment preparation."
    DNF_INSTALL "nfs-kernel-server nfs-client rpcbind"
    systemctl stop firewalld || true
    iptables -F
    SSH_CMD "systemctl stop firewalld || true;iptables -F" ${NODE2_IPV4} ${NODE2_PASSWORD} ${NODE2_USER}
    LOG_INFO "Environmental preparation is over."
}

function run_test() {
    LOG_INFO "Start executing testcase."
    SSH_CMD "dnf -y install nfs-kernel-server nfs-client rpcbind" ${NODE2_IPV4} ${NODE2_PASSWORD} ${NODE2_USER}
    CHECK_RESULT $? 0 0 "install nfs-utils on NODE2 failed"
    SSH_CMD "rpm -q nfs-kernel-server nfs-client rpcbind" ${NODE2_IPV4} ${NODE2_PASSWORD} ${NODE2_USER}
    CHECK_RESULT $? 0 0 "nfs packages missing on NODE2 after install"
    SSH_CMD "mkdir /home/nfs;mv /etc/exports /etc/exports.bak;
	echo '/home/nfs *(rw,sync,all_squash)' >/etc/exports; exportfs -avr" ${NODE2_IPV4} ${NODE2_PASSWORD} ${NODE2_USER}
    CHECK_RESULT $?
    SSH_CMD "systemctl restart nfs-server rpcbind || true;mkfs.ext4 -F /dev/${remote_disk};
	mount /dev/${remote_disk} /home/nfs;chmod -R 777 /home/nfs" ${NODE2_IPV4} ${NODE2_PASSWORD} ${NODE2_USER}
    CHECK_RESULT $?
    mkdir /home/client
    chmod 777 -R /home/client
    systemctl restart nfs-server rpcbind || true
    mount -t nfs ${NODE2_IPV4}:/home/nfs /home/client
    CHECK_RESULT $?
    df -h | grep ${NODE2_IPV4}
    CHECK_RESULT $?
    SSH_CMD "dd if=/dev/zero of=/home/nfs/test bs=1k count=1" ${NODE2_IPV4} ${NODE2_PASSWORD} ${NODE2_USER}
    dd if=/dev/zero of=/home/client/test1 bs=1M count=1
    CHECK_RESULT $? 
    SSH_CMD "rm -rf /home/nfs/*" ${NODE2_IPV4} ${NODE2_PASSWORD} ${NODE2_USER}
    SLEEP_WAIT 2
    dd if=/dev/zero of=/home/client/test1 bs=1M count=1
    CHECK_RESULT $?
    LOG_INFO "End of testcase execution."
}

function post_test() {
    LOG_INFO "start environment cleanup."
    umount /home/client
    SLEEP_WAIT 2
    LOG_INFO "removing nfs-kernel-server nfs-client rpcbind"
    SSH_CMD "umount /home/nfs;rm -rf /home/nfs;dnf remove -y nfs-kernel-server nfs-client rpcbind;mv -f /etc/exports.bak /etc/exports;
    umount /home/nfs; systemctl start firewalld || true" ${NODE2_IPV4} ${NODE2_PASSWORD} ${NODE2_USER}
    LOG_INFO "NODE2 rpm -q after remove: $(SSH_CMD "rpm -q nfs-kernel-server nfs-client rpcbind || true" ${NODE2_IPV4} ${NODE2_PASSWORD} ${NODE2_USER})"
    # 远端卸载的 rc 会被同一条 SSH_CMD 结尾的 systemctl 兜底吞掉，单独确认 NODE2 上的挂载已消失。
    SSH_CMD "! mountpoint -q /home/nfs" ${NODE2_IPV4} ${NODE2_PASSWORD} ${NODE2_USER}
    CHECK_RESULT $? 0 0 "NODE2 /home/nfs is still mounted after umount"
    rmdir /home/client
    systemctl start firewalld || true
    DNF_REMOVE
    LOG_INFO "Finish environment cleanup."
}

main $@
