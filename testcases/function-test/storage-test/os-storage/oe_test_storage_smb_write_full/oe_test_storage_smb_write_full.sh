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
# @Desc      :   SMB mount
# #############################################

source "${OET_PATH}"/libs/locallibs/common_lib.sh
function config_params() {
    LOG_INFO "Start loading data!"
    # 在 node2 上取盘：后面的 mkfs.ext4 / mount 都是通过 SSH_CMD 在 node2 执行。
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
    DNF_INSTALL "openssh-clients firewalld policycoreutils procps selinux-tools"
    LOG_INFO "Start environment preparation."
    SSH_CMD "setenforce 1" "${NODE2_IPV4}" "${NODE2_PASSWORD}" "${NODE2_USER}"
    SSH_CMD "getenforce | grep Disabled" "${NODE2_IPV4}" "${NODE2_PASSWORD}" "${NODE2_USER}" && exit 255
    SSH_CMD "dnf -y install samba" "${NODE2_IPV4}" "${NODE2_PASSWORD}" "${NODE2_USER}"
    CHECK_RESULT $? 0 0 "install samba on NODE2 failed"
    SSH_CMD "rpm -q samba" "${NODE2_IPV4}" "${NODE2_PASSWORD}" "${NODE2_USER}"
    CHECK_RESULT $? 0 0 "samba package missing on NODE2 after install"
    SSH_CMD "sed -i '/testsamba/d' /etc/security/opasswd;useradd testsamba;
    (echo \\\"${NODE1_PASSWORD}\\\";echo \\\"${NODE1_PASSWORD}\\\") | smbpasswd -a testsamba -s" \
        "${NODE2_IPV4}" "${NODE2_PASSWORD}" "${NODE2_USER}"
    SSH_CMD "cp -a /etc/samba/smb.conf /etc/samba/smb.conf.bak;echo  \\\" \\\" >> /etc/samba/smb.conf;
	echo  \\\"\\[testsamba\\]\\\" >> /etc/samba/smb.conf;
	echo  \\\"\\tcomment = public stuff\\\" >> /etc/samba/smb.conf;
	echo  \\\"\\tpath = /home/testsamba\\\" >> /etc/samba/smb.conf;
	echo  \\\"\\tpath = /home/testsamba\\\" >> /etc/samba/smb.conf;
	echo  \\\"\\twriteable = yes\\\" >> /etc/samba/smb.conf" "${NODE2_IPV4}" "${NODE2_PASSWORD}" "${NODE2_USER}"
    SSH_CMD "systemctl start smb" "${NODE2_IPV4}" "${NODE2_PASSWORD}" "${NODE2_USER}"
    CHECK_RESULT $? 0 0 "start smb on NODE2 failed"
    SSH_CMD "systemctl is-active smb" "${NODE2_IPV4}" "${NODE2_PASSWORD}" "${NODE2_USER}"
    CHECK_RESULT $? 0 0 "smb not active on NODE2"
    SSH_CMD "systemctl enable smb" "${NODE2_IPV4}" "${NODE2_PASSWORD}" "${NODE2_USER}"
    CHECK_RESULT $? 0 0 "enable smb on NODE2 failed"
    SSH_CMD "systemctl stop firewalld || true;setsebool samba_export_all_ro on;setsebool samba_export_all_rw on" "${NODE2_IPV4}" "${NODE2_PASSWORD}" "${NODE2_USER}"
    DNF_INSTALL cifs-utils
    systemctl stop firewalld || true
    mkdir -p /home/client
    LOG_INFO "Environmental preparation is over."
}

function run_test() {
    LOG_INFO "Start executing testcase."
    SSH_CMD "grep 'testsamba' /etc/passwd" "${NODE2_IPV4}" "${NODE2_PASSWORD}" "${NODE2_USER}"
    CHECK_RESULT $?
    SSH_CMD "ps -ef | grep -v 'grep' | grep -i 'smb'" "${NODE2_IPV4}" "${NODE2_PASSWORD}" "${NODE2_USER}"
    CHECK_RESULT $?
    test -d /home/client
    CHECK_RESULT $?
    SSH_CMD "mkfs.ext4 /dev/\\\"${remote_disk}\\\"" "${NODE2_IPV4}" "${NODE2_PASSWORD}" "${NODE2_USER}"
    CHECK_RESULT $?
    SSH_CMD "mount /dev/\\\"${remote_disk}\\\" /home/testsamba" "${NODE2_IPV4}" "${NODE2_PASSWORD}" "${NODE2_USER}"
    CHECK_RESULT $?
    SSH_CMD "chmod 777 /home/testsamba" "${NODE2_IPV4}" "${NODE2_PASSWORD}" "${NODE2_USER}"
    CHECK_RESULT $?
    mount -t cifs -o username=testsamba,password="${NODE1_PASSWORD}" //"${NODE2_IPV4}"/testsamba /home/client
    CHECK_RESULT $?
    df -h | grep -i '/home/client' | grep "${NODE2_IPV4}"
    CHECK_RESULT $?
    SSH_CMD "dd if=/dev/zero of=/home/testsamba/test bs=1k" "${NODE2_IPV4}" "${NODE2_PASSWORD}" "${NODE2_USER}"
    CHECK_RESULT $? 1
    dd if=/dev/zero of=/home/client/test1 bs=1M count=2 oflag=sync
    CHECK_RESULT $? 1
    SSH_CMD "rm -rf /home/testsamba/test" "${NODE2_IPV4}" "${NODE2_PASSWORD}" "${NODE2_USER}"
    CHECK_RESULT $?
    dd if=/dev/zero of=/home/client/test1 bs=1M count=2
    CHECK_RESULT $?
    LOG_INFO "End of testcase execution."
}

function post_test() {
    LOG_INFO "start environment cleanup."
    umount /home/client
    rmdir /home/client
    LOG_INFO "removing samba"
    SSH_CMD "umount /home/testsamba;systemctl stop smb || true;rm -f /etc/samba/smb.conf;mv /etc/samba/smb.conf.bak /etc/samba/smb.conf;
    dnf remove samba -y;userdel -r testsamba; systemctl start firewalld || true" "${NODE2_IPV4}" "${NODE2_PASSWORD}" "${NODE2_USER}"
    LOG_INFO "NODE2 rpm -q after remove: $(SSH_CMD "rpm -q samba || true" "${NODE2_IPV4}" "${NODE2_PASSWORD}" "${NODE2_USER}")"
    # 远端卸载的 rc 会被同一条 SSH_CMD 里的 systemctl 兜底吞掉，单独确认 NODE2 上的挂载已消失。
    SSH_CMD "! mountpoint -q /home/testsamba" "${NODE2_IPV4}" "${NODE2_PASSWORD}" "${NODE2_USER}"
    CHECK_RESULT $? 0 0 "NODE2 /home/testsamba is still mounted after umount"
    DNF_REMOVE "$@"
    LOG_INFO "Finish environment cleanup."
}

main "$@"
