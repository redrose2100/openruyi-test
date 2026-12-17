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
# @Desc      :   Perform multi-user SMB mount
# #############################################

source "${OET_PATH}"/libs/locallibs/common_lib.sh
function pre_test() {
    LOG_INFO "Diagnostics: systemctl list-unit-files | grep -E firewalld|smb|nfs|rpc-rquotad: $(systemctl list-unit-files 2>&1 | grep -E "firewalld|smb|nfs|rpc-rquotad" 2>&1)"
    DNF_INSTALL "openssh-clients firewalld selinux-tools"
    LOG_INFO "Start environment preparation."
    SSH_CMD "dnf -y install samba policycoreutils" "${NODE2_IPV4}" "${NODE2_PASSWORD}" "${NODE2_USER}"
    CHECK_RESULT $? 0 0 "install samba on NODE2 failed"
    SSH_CMD "rpm -q samba policycoreutils" "${NODE2_IPV4}" "${NODE2_PASSWORD}" "${NODE2_USER}"
    CHECK_RESULT $? 0 0 "samba packages missing on NODE2 after install"
    SSH_CMD "sed -i '/testsamba/d' /etc/security/opasswd;useradd testsamba;
	(echo ${NODE1_PASSWORD};echo ${NODE1_PASSWORD}) | smbpasswd -a testsamba -s" \
        "${NODE2_IPV4}" "${NODE2_PASSWORD}" "${NODE2_USER}"
    SSH_CMD "cp -a /etc/samba/smb.conf /etc/samba/smb.conf.bak;echo  \\\" \\\" >> /etc/samba/smb.conf;
	echo  \\\"\\[testsamba\\]\\\" >> /etc/samba/smb.conf;echo  \\\"\\tcomment = public stuff\\\" >> /etc/samba/smb.conf;
	echo  \\\"\\tpath = /home/testsamba\\\" >> /etc/samba/smb.conf" "${NODE2_IPV4}" "${NODE2_PASSWORD}" "${NODE2_USER}"
    SSH_CMD "systemctl start smb" "${NODE2_IPV4}" "${NODE2_PASSWORD}" "${NODE2_USER}"
    CHECK_RESULT $? 0 0 "start smb on NODE2 failed"
    SSH_CMD "systemctl is-active smb" "${NODE2_IPV4}" "${NODE2_PASSWORD}" "${NODE2_USER}"
    CHECK_RESULT $? 0 0 "smb not active on NODE2"
    SSH_CMD "systemctl enable smb" "${NODE2_IPV4}" "${NODE2_PASSWORD}" "${NODE2_USER}"
    CHECK_RESULT $? 0 0 "enable smb on NODE2 failed"
    SSH_CMD "systemctl stop firewalld || true;setsebool samba_export_all_ro on;setsebool samba_export_all_rw on;chmod 755 /home/testsamba" \
        "${NODE2_IPV4}" "${NODE2_PASSWORD}" "${NODE2_USER}"
    DNF_INSTALL cifs-utils
    systemctl stop firewalld || true
    mkdir -p /home/client
    touch /root/smb.cred
    echo "username=testsamba" >>/root/smb.cred
    echo "password=${NODE1_PASSWORD}" >>/root/smb.cred
    chmod 600 /root/smb.cred
    cp -a /etc/fstab /etc/fstab.bak
    echo "//${NODE2_IPV4}/testsamba /home/client cifs multiuser,sec=ntlmssp,credentials=/root/smb.cred  0 0" >>/etc/fstab
    echo "Environmental preparation is over."
}

function run_test() {
    LOG_INFO "Start executing testcase."
    mount /home/client
    CHECK_RESULT $?
    df -h | grep -i '/home/client' | grep "${NODE2_IPV4}"
    CHECK_RESULT $?
    expect -c "
        log_file testlog
		spawn cifscreds add -u SMB_user_name ${NODE2_IPV4}
		expect \"*assword*\" 
		send \"${NODE2_PASSWORD}\\r\"
		expect eof
	"
    grep -iE "fail|error" testlog
    CHECK_RESULT $? 1
    LOG_INFO "End of testcase execution."
}

function post_test() {
    LOG_INFO "start environment cleanup."
    umount /home/client
    rmdir /home/client
    LOG_INFO "removing samba policycoreutils"
    SSH_CMD "systemctl stop smb || true; rm -f /etc/samba/smb.conf;mv /etc/samba/smb.conf.bak /etc/samba/smb.conf;
    dnf remove samba policycoreutils -y; userdel -r testsamba; systemctl start firewalld || true" "${NODE2_IPV4}" "${NODE2_PASSWORD}" "${NODE2_USER}"
    LOG_INFO "NODE2 rpm -q after remove: $(SSH_CMD "rpm -q samba policycoreutils || true" "${NODE2_IPV4}" "${NODE2_PASSWORD}" "${NODE2_USER}")"
    DNF_REMOVE "$@"
    rm -f /root/smb.cred /etc/fstab
    mv /etc/fstab.bak /etc/fstab
    systemctl start firewalld || true
    rm -rf testlog*
    LOG_INFO "Finish environment cleanup."
}

main "$@"
