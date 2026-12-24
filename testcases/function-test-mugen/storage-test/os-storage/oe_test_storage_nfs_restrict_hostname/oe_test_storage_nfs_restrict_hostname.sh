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
# @Desc      :   Restrict which hosts are allowed to mount by hostname
# #############################################

source "${OET_PATH}"/libs/locallibs/common_lib.sh
function config_params() {
    LOG_INFO "Start loading data!"
    host_name=$(hostname)
    LOG_INFO "Loading data is complete!"
}

function pre_test() {
    LOG_INFO "Diagnostics: systemctl list-unit-files | grep -E firewalld|smb|nfs|rpc-rquotad: $(systemctl list-unit-files 2>&1 | grep -E "firewalld|smb|nfs|rpc-rquotad" 2>&1)"
    DNF_INSTALL "openssh-clients firewalld hostname iptables-legacy nfs-kernel-server rpcbind"
    LOG_INFO "Start environment preparation."
    DNF_INSTALL "nfs-kernel-server nfs-client rpcbind"
    systemctl stop firewalld || true
    iptables -F
    SSH_CMD "systemctl stop firewalld || true;iptables -F" "${NODE2_IPV4}" "${NODE2_PASSWORD}" "${NODE2_USER}"
    SSH_CMD "dnf -y install nfs-kernel-server nfs-client rpcbind" "${NODE2_IPV4}" "${NODE2_PASSWORD}" "${NODE2_USER}"
    CHECK_RESULT $? 0 0 "install nfs-utils on NODE2 failed"
    SSH_CMD "rpm -q nfs-kernel-server nfs-client rpcbind" "${NODE2_IPV4}" "${NODE2_PASSWORD}" "${NODE2_USER}"
    CHECK_RESULT $? 0 0 "nfs packages missing on NODE2 after install"
    SSH_CMD "mkdir /home/nfs;chmod 777 /home/nfs;
    mv /etc/exports /etc/exports.bak;echo \\\"${NODE1_IPV4} ${host_name}\\\" >>/etc/hosts;
    echo '/home/nfs ${host_name}(rw,sync,all_squash)' >/etc/exports" "${NODE2_IPV4}" "${NODE2_PASSWORD}" "${NODE2_USER}"
    SSH_CMD "exportfs -avr; systemctl restart nfs-server rpcbind || true" "${NODE2_IPV4}" "${NODE2_PASSWORD}" "${NODE2_USER}"
    mkdir -p /home/client
    systemctl restart nfs-server rpcbind || true
    LOG_INFO "Environmental preparation is over."
}

function run_test() {
    LOG_INFO "Start executing testcase."  
    mount -t nfs "${NODE2_IPV4}":/home/nfs /home/client
    CHECK_RESULT $? 0 0 "mount -t nfs \"\${NODE2_IPV4}\":/home/nfs /home/client failed: rc=$?"
    df -h | grep "${NODE2_IPV4}"
    CHECK_RESULT $? 0 0 "df -h | grep \"\${NODE2_IPV4}\" failed: rc=$?"
    LOG_INFO "End of testcase execution."
}

function post_test() {
    LOG_INFO "start environment cleanup."
    umount /home/client
    rmdir /home/client
    LOG_INFO "removing nfs-kernel-server nfs-client rpcbind"
    SSH_CMD "rm -rf /home/nfs;dnf remove -y nfs-kernel-server nfs-client rpcbind;[ -f /etc/exports.bak ] && mv -f /etc/exports.bak /etc/exports || true;
    sed -i \\\"/${NODE1_IPV4}/d\\\" /etc/hosts" "${NODE2_IPV4}" "${NODE2_PASSWORD}" "${NODE2_USER}"
    LOG_INFO "NODE2 rpm -q after remove: $(SSH_CMD "rpm -q nfs-kernel-server nfs-client rpcbind || true" "${NODE2_IPV4}" "${NODE2_PASSWORD}" "${NODE2_USER}")"
    systemctl start firewalld || true
    DNF_REMOVE "$@"
    LOG_INFO "Finish environment cleanup."
}

main "$@"
