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
# @Desc      :   Mounting NFS supports read-only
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
    mv /etc/exports /etc/exports.bak;echo '/home/nfs *(ro,sync,all_squash)' >/etc/exports;" ${NODE2_IPV4} ${NODE2_PASSWORD} ${NODE2_USER}
    SSH_CMD "exportfs -avr" ${NODE2_IPV4} ${NODE2_PASSWORD} ${NODE2_USER}
    CHECK_RESULT $?
    SSH_CMD "systemctl restart nfs-server rpcbind || true" ${NODE2_IPV4} ${NODE2_PASSWORD} ${NODE2_USER}
    # 同一套件前序用例可能留下同目录挂载（日志里的 "Stale file handle"）。
    umount /home/client 2>/dev/null || true
    ! mountpoint -q /home/client
    CHECK_RESULT $? 0 0 "/home/client is still mounted after umount"
    rm -rf /home/client
    mkdir /home/client
    systemctl restart nfs-server rpcbind || true
    mount -t nfs ${NODE2_IPV4}:/home/nfs /home/client
    CHECK_RESULT $?
    df -h | grep ${NODE2_IPV4}
    CHECK_RESULT $?
    test -f /home/client/testnfs
    CHECK_RESULT $?
    echo 'test' >/home/client/testnfs
    CHECK_RESULT $? 1
    LOG_INFO "End of testcase execution."
}

function post_test() {
    LOG_INFO "start environment cleanup."
    umount /home/client
    rmdir /home/client
    LOG_INFO "removing nfs-kernel-server nfs-client rpcbind"
    # run_test 里的备份是 `mv /etc/exports /etc/exports.bak`，节点上 /etc/exports 本来
    # 就可能不存在（文件由 nfs-server 首次安装生成），此时备份没建成，这里的还原
    # 会以 "mv: cannot stat '/etc/exports.bak'" rc=1 结束，SSH_CMD 判整例失败。
    SSH_CMD "rm -rf /home/nfs;dnf remove -y nfs-kernel-server nfs-client rpcbind;[ -f /etc/exports.bak ] && mv -f /etc/exports.bak /etc/exports || true" ${NODE2_IPV4} ${NODE2_PASSWORD} ${NODE2_USER}
    LOG_INFO "NODE2 rpm -q after remove: $(SSH_CMD "rpm -q nfs-kernel-server nfs-client rpcbind || true" ${NODE2_IPV4} ${NODE2_PASSWORD} ${NODE2_USER})"
    DNF_REMOVE
    LOG_INFO "Finish environment cleanup."
}

main $@
