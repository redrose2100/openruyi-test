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
# @Date      :   2020-5-8
# @License   :   Mulan PSL v2
# @Desc      :   NFS network latency
# #############################################

source ${OET_PATH}/libs/locallibs/common_lib.sh
function pre_test() {
    LOG_INFO "Diagnostics: systemctl list-unit-files | grep -E firewalld|smb|nfs|rpc-rquotad: $(systemctl list-unit-files 2>&1 | grep -E "firewalld|smb|nfs|rpc-rquotad" 2>&1)"
    DNF_INSTALL "openssh-clients firewalld iptables-legacy nfs-kernel-server rpcbind"
    LOG_INFO "Start environment preparation."
    DNF_INSTALL "nfs-kernel-server nfs-client rpcbind"
    SSH_CMD "systemctl stop firewalld || true;iptables -F" ${NODE2_IPV4} ${NODE2_PASSWORD} ${NODE2_USER}
    LOG_INFO "Environmental preparation is over."
}

function run_test() {
    LOG_INFO "Start executing testcase."
    SSH_CMD "dnf -y install nfs-kernel-server nfs-client rpcbind" ${NODE2_IPV4} ${NODE2_PASSWORD} ${NODE2_USER}
    CHECK_RESULT $? 0 0 "install nfs-utils on NODE2 failed"
    SSH_CMD "rpm -q nfs-kernel-server nfs-client rpcbind" ${NODE2_IPV4} ${NODE2_PASSWORD} ${NODE2_USER}
    CHECK_RESULT $? 0 0 "nfs packages missing on NODE2 after install"
    SSH_CMD "mkdir /home/nfs;touch /home/nfs/testnfs;chmod -R 777 /home/nfs;
    mv /etc/exports /etc/exports.bak;echo '/home/nfs *(rw,sync,all_squash)' >/etc/exports" ${NODE2_IPV4} ${NODE2_PASSWORD} ${NODE2_USER}
    SSH_CMD "exportfs -avr" ${NODE2_IPV4} ${NODE2_PASSWORD} ${NODE2_USER}
    CHECK_RESULT $?
    SSH_CMD "systemctl enable nfs-server rpcbind || true;systemctl restart nfs-server rpcbind || true" ${NODE2_IPV4} ${NODE2_PASSWORD} ${NODE2_USER}

    SLEEP_WAIT 5
    mount -t nfs ${NODE2_IPV4}:/home/nfs /mnt
    CHECK_RESULT $?
    df -h | grep ${NODE2_IPV4}
    CHECK_RESULT $?
    test -f /mnt/testnfs
    CHECK_RESULT $?
    SSH_CMD "tc qdisc add dev ${NODE2_NIC} root netem delay 300ms" ${NODE2_IPV4} ${NODE2_PASSWORD} ${NODE2_USER}
    CHECK_RESULT $?
    SSH_CMD "echo hello > /home/nfs/test;chmod 775 /home/nfs/test" ${NODE2_IPV4} ${NODE2_PASSWORD} ${NODE2_USER}
    CHECK_RESULT $?
    grep "hello" /mnt/test
    CHECK_RESULT $?
    LOG_INFO "End of testcase execution."
}

function post_test() {
    LOG_INFO "start environment cleanup."
    umount /mnt
    LOG_INFO "removing nfs-kernel-server nfs-client rpcbind"
    SSH_CMD "tc qdisc del dev ${NODE2_NIC} root netem delay 300ms;rm -rf /home/nfs;dnf remove -y nfs-kernel-server nfs-client rpcbind;
    [ -f /etc/exports.bak ] && mv -f /etc/exports.bak /etc/exports || true" ${NODE2_IPV4} ${NODE2_PASSWORD} ${NODE2_USER}
    LOG_INFO "NODE2 rpm -q after remove: $(SSH_CMD "rpm -q nfs-kernel-server nfs-client rpcbind || true" ${NODE2_IPV4} ${NODE2_PASSWORD} ${NODE2_USER})"
    DNF_REMOVE
    LOG_INFO "Finish environment cleanup."
}

main $@
