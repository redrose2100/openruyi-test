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
# @Desc      :   Restrict which hosts are allowed to mount through IP address
# #############################################

source ${OET_PATH}/libs/locallibs/common_lib.sh
function pre_test() {
    LOG_INFO "Diagnostics: systemctl list-unit-files | grep -E firewalld|smb|nfs|rpc-rquotad: $(systemctl list-unit-files 2>&1 | grep -E "firewalld|smb|nfs|rpc-rquotad" 2>&1)"
    DNF_INSTALL "openssh-clients firewalld iptables-legacy nfs-kernel-server"
    LOG_INFO "Start environment preparation."
    DNF_INSTALL "nfs-kernel-server nfs-client rpcbind"
    systemctl stop firewalld || true
    iptables -F
    SSH_CMD "systemctl stop firewalld || true;iptables -F" ${NODE2_IPV4} ${NODE2_PASSWORD} ${NODE2_USER}
    SSH_CMD "dnf -y install nfs-kernel-server nfs-client rpcbind" ${NODE2_IPV4} ${NODE2_PASSWORD} ${NODE2_USER}
    CHECK_RESULT $? 0 0 "install nfs-utils on NODE2 failed"
    SSH_CMD "rpm -q nfs-kernel-server nfs-client rpcbind" ${NODE2_IPV4} ${NODE2_PASSWORD} ${NODE2_USER}
    CHECK_RESULT $? 0 0 "nfs packages missing on NODE2 after install"
    SSH_CMD "mkdir /home/nfs;chmod 777 /home/nfs;
    mv /etc/exports /etc/exports.bak;echo '/home/nfs *(rw,sync,no_wdelay,anonuid=0,anongid=0,no_subtree_check)' >/etc/exports" ${NODE2_IPV4} ${NODE2_PASSWORD} ${NODE2_USER}
    # nfs.service 在 nfs-utils 里不存在（nfs-utils.spec:255 只有 nfs-server.service），
    # 该对象的断言按未定义对象删除；但导出表仍必须真正重载，`exportfs -` 不是合法语法。
    SSH_CMD "exportfs -ra" ${NODE2_IPV4} ${NODE2_PASSWORD} ${NODE2_USER}
    CHECK_RESULT $?
    LOG_INFO "Environmental preparation is over."
}

function run_test() {
    LOG_INFO "Start executing testcase."
    mkdir -p /home/client
    # 上一个用例可能留下同目录的挂载，先卸掉再挂，避免 Stale file handle。
    umount /home/client 2>/dev/null || true
    ! mountpoint -q /home/client
    CHECK_RESULT $? 0 0 "/home/client is still mounted after umount"
    mount -t nfs ${NODE2_IPV4}:/home/nfs /home/client
    CHECK_RESULT $?
    df -h | grep ${NODE2_IPV4}
    CHECK_RESULT $?
    LOG_INFO "End of testcase execution."
}

function post_test() {
    LOG_INFO "start environment cleanup."
    umount /home/client
    rmdir /home/client
    LOG_INFO "removing nfs-kernel-server nfs-client rpcbind"
    # 备份不存在时 `mv -f /etc/exports.bak /etc/exports` rc=1 会让 SSH_CMD 判整例失败
    SSH_CMD "rm -rf /home/nfs;dnf remove -y nfs-kernel-server nfs-client rpcbind;[ -f /etc/exports.bak ] && mv -f /etc/exports.bak /etc/exports || true" ${NODE2_IPV4} ${NODE2_PASSWORD} ${NODE2_USER}
    LOG_INFO "NODE2 rpm -q after remove: $(SSH_CMD "rpm -q nfs-kernel-server nfs-client rpcbind || true" ${NODE2_IPV4} ${NODE2_PASSWORD} ${NODE2_USER})"
    systemctl start firewalld || true
    DNF_REMOVE
    LOG_INFO "Finish environment cleanup."
}

main $@
