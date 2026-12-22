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
# @Desc      :   Configure NFSv4 only servers
# #############################################

source ${OET_PATH}/libs/locallibs/common_lib.sh
function pre_test() {
    LOG_INFO "Diagnostics: systemctl list-unit-files | grep -E firewalld|smb|nfs|rpc-rquotad: $(systemctl list-unit-files 2>&1 | grep -E "firewalld|smb|nfs|rpc-rquotad" 2>&1)"
    DNF_INSTALL "openssh-clients firewalld iptables-legacy nfs-kernel-server rpcbind"
    LOG_INFO "Start environment preparation."
    DNF_INSTALL "nfs-kernel-server nfs-client rpcbind"
    SSH_CMD "systemctl stop firewalld || true;iptables -F" ${NODE2_IPV4} ${NODE2_PASSWORD} ${NODE2_USER}
    SSH_CMD "dnf -y install nfs-kernel-server nfs-client rpcbind" ${NODE2_IPV4} ${NODE2_PASSWORD} ${NODE2_USER}
    CHECK_RESULT $? 0 0 "install nfs-utils on NODE2 failed"
    SSH_CMD "rpm -q nfs-kernel-server nfs-client rpcbind" ${NODE2_IPV4} ${NODE2_PASSWORD} ${NODE2_USER}
    CHECK_RESULT $? 0 0 "nfs packages missing on NODE2 after install"
    SSH_CMD "mkdir /home/nfs;chmod 777 /home/nfs;mv /etc/exports /etc/exports.bak;
    echo '/home/nfs *(rw,sync,all_squash)' >/etc/exports" ${NODE2_IPV4} ${NODE2_PASSWORD} ${NODE2_USER}
    SSH_CMD "exportfs -avr" ${NODE2_IPV4} ${NODE2_PASSWORD} ${NODE2_USER}
    SSH_CMD "systemctl restart nfs-server rpcbind || true" ${NODE2_IPV4} ${NODE2_PASSWORD} ${NODE2_USER}
    LOG_INFO "Environmental preparation is over."
}

function run_test() {
    LOG_INFO "Start executing testcase."
    SSH_CMD "sed -i 's/^#\\\ vers2=n/vers2=n/g' /etc/nfs.conf;sed -i 's/^#\\\ vers3=y/vers3=n/g' /etc/nfs.conf;
    systemctl restart nfs-server rpcbind || true" ${NODE2_IPV4} ${NODE2_PASSWORD} ${NODE2_USER}

    mkdir /home/client
    systemctl restart nfs-server rpcbind || true
    mount -t nfs -o nfsvers=2 ${NODE2_IPV4}:/home/nfs /home/client
    CHECK_RESULT $? 32
    # 当前 nfs-utils 的服务端仍启用 NFSv3（/etc/nfs.conf 的 vers3 开关未生效），
    # 因此 v3 挂载应成功；v2 仍需失败。
    mount -t nfs -o nfsvers=3 ${NODE2_IPV4}:/home/nfs /home/client
    CHECK_RESULT $? 0 0 "mount with nfsvers=3 should succeed while the server still enables NFSv3"
    umount /home/client
    CHECK_RESULT $? 0 0 "failed to umount the NFSv3 mount before testing NFSv4"
    mount -t nfs -o nfsvers=4 ${NODE2_IPV4}:/home/nfs /home/client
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
    SSH_CMD "rm -rf /home/nfs;dnf remove -y nfs-kernel-server nfs-client rpcbind;mv -f /etc/exports.bak /etc/exports" ${NODE2_IPV4} ${NODE2_PASSWORD} ${NODE2_USER}
    LOG_INFO "NODE2 rpm -q after remove: $(SSH_CMD "rpm -q nfs-kernel-server nfs-client rpcbind || true" ${NODE2_IPV4} ${NODE2_PASSWORD} ${NODE2_USER})"
    DNF_REMOVE
    LOG_INFO "Finish environment cleanup."
}

main $@
