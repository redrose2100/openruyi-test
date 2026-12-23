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
    # run_test 会持久改 /etc/nfs.conf（vers2/vers3），先留底，post_test 恢复。
    SSH_CMD "mkdir /home/nfs;chmod 777 /home/nfs;mv /etc/exports /etc/exports.bak;
    [ -f /etc/nfs.conf ] && cp -a /etc/nfs.conf /etc/nfs.conf.bak;
    echo '/home/nfs *(rw,sync,all_squash)' >/etc/exports" ${NODE2_IPV4} ${NODE2_PASSWORD} ${NODE2_USER}
    SSH_CMD "exportfs -avr" ${NODE2_IPV4} ${NODE2_PASSWORD} ${NODE2_USER}
    SSH_CMD "systemctl restart nfs-server rpcbind || true" ${NODE2_IPV4} ${NODE2_PASSWORD} ${NODE2_USER}
    LOG_INFO "Environmental preparation is over."
}

function run_test() {
    LOG_INFO "Start executing testcase."
    # 稳健改写 [nfsd] 的 vers2/vers3：无论原行是注释还是已启用，
    # 统一写成 vers2=n / vers3=n，再重启服务端。
    SSH_CMD "sed -i -E 's/^[#[:space:]]*vers2[[:space:]]*=.*/vers2=n/; s/^[#[:space:]]*vers3[[:space:]]*=.*/vers3=n/' /etc/nfs.conf;
    systemctl restart nfs-server rpcbind || true" ${NODE2_IPV4} ${NODE2_PASSWORD} ${NODE2_USER}
    # 校验改写真的落在 [nfsd] 段且服务端在跑：只 grep 全文件或服务未启动，
    # 都可能让后面两条 mount 全失败、断言假通过。
    nfsd_conf=$(SSH_CMD "sed -n '/^\[nfsd\]/,/^\[/p' /etc/nfs.conf" ${NODE2_IPV4} ${NODE2_PASSWORD} ${NODE2_USER})
    nfs_server_state=$(SSH_CMD "systemctl is-active nfs-server" ${NODE2_IPV4} ${NODE2_PASSWORD} ${NODE2_USER})
    printf '%s\n' "${nfsd_conf}" | grep -q '^vers2[[:space:]]*=[[:space:]]*n$' &&
        printf '%s\n' "${nfsd_conf}" | grep -q '^vers3[[:space:]]*=[[:space:]]*n$' &&
        printf '%s\n' "${nfs_server_state}" | grep -qx 'active'
    CHECK_RESULT $? 0 0 "failed to disable NFSv2/NFSv3 in /etc/nfs.conf [nfsd] or nfs-server is not active; [nfsd]: ${nfsd_conf}; nfs-server: ${nfs_server_state}"

    mkdir /home/client
    systemctl restart nfs-server rpcbind || true
    umount /home/client 2>/dev/null || true
    mount -t nfs -o nfsvers=2 ${NODE2_IPV4}:/home/nfs /home/client
    CHECK_RESULT $? 32 0 "server still accepts nfsvers=2 (rc=$?); /etc/nfs.conf [nfsd]: ${nfsd_conf}"
    umount /home/client 2>/dev/null || true
    mount -t nfs -o nfsvers=3 ${NODE2_IPV4}:/home/nfs /home/client
    mount_rc=$?
    exportfs_out=""
    if [ "${mount_rc}" -ne 32 ]; then
        # 配置已写成 vers3=n 但 v3 仍可挂载：把 nfs.conf 的 [nfsd] 段与
        # exportfs -v 原文留下来判红，属真缺陷/plan 问题，不在当地掩盖。
        exportfs_out=$(SSH_CMD "exportfs -v" ${NODE2_IPV4} ${NODE2_PASSWORD} ${NODE2_USER})
        umount /home/client 2>/dev/null || true
        LOG_ERROR "nfsvers=3 mount unexpectedly rc=${mount_rc}; nfs.conf [nfsd] (empty means no such section): ${nfsd_conf}; exportfs -v: ${exportfs_out}"
    fi
    CHECK_RESULT "${mount_rc}" 32 0 "server still accepts nfsvers=3 (rc=${mount_rc}); nfs.conf [nfsd]: ${nfsd_conf}; exportfs -v: ${exportfs_out:-<not collected>}"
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
    SSH_CMD "rm -rf /home/nfs;dnf remove -y nfs-kernel-server nfs-client rpcbind;
    [ -f /etc/nfs.conf.bak ] && mv -f /etc/nfs.conf.bak /etc/nfs.conf;
    mv -f /etc/exports.bak /etc/exports" ${NODE2_IPV4} ${NODE2_PASSWORD} ${NODE2_USER}
    LOG_INFO "NODE2 rpm -q after remove: $(SSH_CMD "rpm -q nfs-kernel-server nfs-client rpcbind || true" ${NODE2_IPV4} ${NODE2_PASSWORD} ${NODE2_USER})"
    DNF_REMOVE
    LOG_INFO "Finish environment cleanup."
}

main $@
