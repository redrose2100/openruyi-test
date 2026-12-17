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
# @Desc      :   Enables users to share directories on Samba servers
# #############################################

source ${OET_PATH}/libs/locallibs/common_lib.sh
function pre_test() {
    LOG_INFO "Diagnostics: systemctl list-unit-files | grep -E firewalld|smb|nfs|rpc-rquotad: $(systemctl list-unit-files 2>&1 | grep -E "firewalld|smb|nfs|rpc-rquotad" 2>&1)"
    DNF_INSTALL "openssh-clients policycoreutils samba firewalld python-policycoreutils selinux-tools"
    LOG_INFO "Start environment preparation."
    # 子包名是 python-policycoreutils (policycoreutils.spec:92)，不是 Fedora 的
    # policycoreutils-python-utils；装错会让整条 yum 事务失败，samba 也装不上。
    SSH_CMD "dnf -y install samba python-policycoreutils" ${NODE2_IPV4} ${NODE2_PASSWORD} ${NODE2_USER}
    CHECK_RESULT $? 0 0 "install samba on NODE2 failed"
    SSH_CMD "rpm -q samba python-policycoreutils" ${NODE2_IPV4} ${NODE2_PASSWORD} ${NODE2_USER}
    CHECK_RESULT $? 0 0 "samba packages missing on NODE2 after install"
    SSH_CMD "grep 'example' /etc/group || groupadd example;
    sed -i '/testsamba/d' /etc/security/opasswd;useradd testsamba;
    (echo ${NODE1_PASSWORD};echo ${NODE1_PASSWORD}) | smbpasswd -a testsamba -s" \
        ${NODE2_IPV4} ${NODE2_PASSWORD} ${NODE2_USER}
    SSH_CMD "test -d /tmp/testsamba || mkdir -p /tmp/testsamba;
    test -d /var/lib/samba/usershares/ || mkdir -p /var/lib/samba/usershares/;
    chgrp example /var/lib/samba/usershares/;chmod 1770 /var/lib/samba/usershares/" \
        ${NODE2_IPV4} ${NODE2_PASSWORD} ${NODE2_USER}
    SSH_CMD "cp -a /etc/samba/smb.conf /etc/samba/smb.conf.bak;echo  \\\" \\\" >> /etc/samba/smb.conf;
    echo  \\\"\\[example\\]\\\" >> /etc/samba/smb.conf;echo  \\\"\\tpath = /tmp/testsamba\\\" >> /etc/samba/smb.conf;
    echo  \\\"\\tread only = no\\\" >> /etc/samba/smb.conf;
    sed -i \\\"/\\[global\\]/a \\tusershare path = /var/lib/samba/usershares/\\\" /etc/samba/smb.conf;
    sed -i \\\"/\\[global\\]/a \\tusershare max shares = 100\\\" /etc/samba/smb.conf;
    sed -i \\\"/\\[global\\]/a \\tusershare prefix allow list = /data /srv\\\" /etc/samba/smb.conf" \
        ${NODE2_IPV4} ${NODE2_PASSWORD} ${NODE2_USER}
    SSH_CMD "systemctl stop firewalld || true; smbcontrol all reload-config" ${NODE2_IPV4} ${NODE2_PASSWORD} ${NODE2_USER}
    SSH_CMD "systemctl restart smb" ${NODE2_IPV4} ${NODE2_PASSWORD} ${NODE2_USER}
    CHECK_RESULT $? 0 0 "start smb on NODE2 failed"
    SSH_CMD "systemctl is-active smb" ${NODE2_IPV4} ${NODE2_PASSWORD} ${NODE2_USER}
    CHECK_RESULT $? 0 0 "smb not active on NODE2"
    SSH_CMD "systemctl enable smb" ${NODE2_IPV4} ${NODE2_PASSWORD} ${NODE2_USER}
    CHECK_RESULT $? 0 0 "enable smb on NODE2 failed"
    SSH_CMD "setsebool -P samba_export_all_ro on;setsebool -p samba_export_all_rw on" ${NODE2_IPV4} ${NODE2_PASSWORD} ${NODE2_USER}
    DNF_INSTALL cifs-utils
    systemctl stop firewalld || true
    mkdir -p /home/client
    LOG_INFO "Environmental preparation is over."
}

function run_test() {
    LOG_INFO "Start executing testcase."
    mount -t cifs -o username=testsamba,password=${NODE1_PASSWORD} //${NODE2_IPV4}/testsamba /home/client
    CHECK_RESULT $?
    df -h | grep -i '/home/client' | grep "${NODE2_IPV4}"
    CHECK_RESULT $?
    LOG_INFO "End of testcase execution."
}

function post_test() {
    LOG_INFO "start environment cleanup."
    umount /home/client
    rmdir /home/client
    LOG_INFO "removing samba python-policycoreutils"
    SSH_CMD "systemctl stop smb || true; rm -f /etc/samba/smb.conf;mv /etc/samba/smb.conf.bak /etc/samba/smb.conf;
    dnf remove samba python-policycoreutils -y;userdel -r testsamba;groupdel example; 
    rm -rf /tmp/testsamba;rm -rf /var/lib/samba/usershares/; systemctl start firewalld || true" ${NODE2_IPV4} ${NODE2_PASSWORD} ${NODE2_USER}
    LOG_INFO "NODE2 rpm -q after remove: $(SSH_CMD "rpm -q samba python-policycoreutils || true" ${NODE2_IPV4} ${NODE2_PASSWORD} ${NODE2_USER})"
    DNF_REMOVE
    LOG_INFO "Finish environment cleanup."
}

main $@
