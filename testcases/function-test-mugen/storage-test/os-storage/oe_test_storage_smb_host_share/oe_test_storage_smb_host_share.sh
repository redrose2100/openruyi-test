#!/usr/bin/bash
#Copyright (c) 2022. Huawei Technologies Co.,Ltd.
##############################################
#@CaseName:   oe_test_storage_smb_host_share
#@Author:     Classicriver_jia
#@Contact:    classicriver_jia@foxmail.com
#@Date:       2020-4-10
#@License:    Mulan PSL v2
#@Desc:       SMB configuration host based shared access
##############################################

source ${OET_PATH}/libs/locallibs/common_lib.sh
function pre_test() {
    LOG_INFO "Diagnostics: systemctl list-unit-files | grep -E firewalld|smb|nfs|rpc-rquotad: $(systemctl list-unit-files 2>&1 | grep -E "firewalld|smb|nfs|rpc-rquotad" 2>&1)"
    DNF_INSTALL "openssh-clients policycoreutils firewalld python-policycoreutils samba selinux-tools"
    LOG_INFO "Start environment preparation."
    # 子包名是 python-policycoreutils (policycoreutils.spec:92)，不是 Fedora 的
    # policycoreutils-python-utils；装错会让整条 yum 事务失败，samba 也装不上。
    SSH_CMD "dnf -y install samba python-policycoreutils" ${NODE2_IPV4} ${NODE2_PASSWORD} ${NODE2_USER}
    CHECK_RESULT $? 0 0 "install samba on NODE2 failed"
    SSH_CMD "rpm -q samba python-policycoreutils" ${NODE2_IPV4} ${NODE2_PASSWORD} ${NODE2_USER}
    CHECK_RESULT $? 0 0 "samba packages missing on NODE2 after install"
    SSH_CMD "sed -i '/testsamba/d' /etc/security/opasswd;useradd testsamba;
	(echo ${NODE1_PASSWORD};echo ${NODE1_PASSWORD}) | smbpasswd -a testsamba -s" \
        ${NODE2_IPV4} ${NODE2_PASSWORD} ${NODE2_USER}
    SSH_CMD "cp -a /etc/hosts /etc/hosts.bak;echo  \\\" \\\" >> /etc/hosts;
	echo \\\"${NODE1_IPV4} client1.example.com\\\" >>/etc/hosts;
	echo \\\"${NODE2_IPV4} client2.example.com\\\" >>/etc/hosts" ${NODE2_IPV4} ${NODE2_PASSWORD} ${NODE2_USER}
    SSH_CMD "test -d /tmp/testsamba || mkdir -p /tmp/testsamba" ${NODE2_IPV4} ${NODE2_PASSWORD} ${NODE2_USER}
    SSH_CMD "cp -a /etc/samba/smb.conf /etc/samba/smb.conf.bak;echo  \\\" \\\" >> /etc/samba/smb.conf;
	echo  \\\"\\[testsamba\\]\\\" >> /etc/samba/smb.conf;echo  \\\"\\tcomment = public stuff\\\" >> /etc/samba/smb.conf;
	echo  \\\"\\tpath = /home/testsamba\\\" >> /etc/samba/smb.conf;
	echo  \\\"\\thosts allow = 127.0.0.1 client1.example.com\\\" >> /etc/samba/smb.conf;
	echo  \\\"\\thosts deny = client2.example.com\\\" >> /etc/samba/smb.conf" ${NODE2_IPV4} ${NODE2_PASSWORD} ${NODE2_USER}
    SSH_CMD "systemctl stop firewalld || true" ${NODE2_IPV4} ${NODE2_PASSWORD} ${NODE2_USER}
    SSH_CMD "systemctl restart smb" ${NODE2_IPV4} ${NODE2_PASSWORD} ${NODE2_USER}
    CHECK_RESULT $? 0 0 "start smb on NODE2 failed"
    SSH_CMD "systemctl is-active smb" ${NODE2_IPV4} ${NODE2_PASSWORD} ${NODE2_USER}
    CHECK_RESULT $? 0 0 "smb not active on NODE2"
    SSH_CMD "systemctl enable smb" ${NODE2_IPV4} ${NODE2_PASSWORD} ${NODE2_USER}
    CHECK_RESULT $? 0 0 "enable smb on NODE2 failed"
    SSH_CMD "setsebool -P samba_export_all_ro on;setsebool -P samba_export_all_rw on" ${NODE2_IPV4} ${NODE2_PASSWORD} ${NODE2_USER}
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
    dnf remove samba python-policycoreutils -y; userdel -r testsamba; systemctl start firewalld || true" ${NODE2_IPV4} ${NODE2_PASSWORD} ${NODE2_USER}
    LOG_INFO "NODE2 rpm -q after remove: $(SSH_CMD "rpm -q samba python-policycoreutils || true" ${NODE2_IPV4} ${NODE2_PASSWORD} ${NODE2_USER})"
    DNF_REMOVE
    systemctl start firewalld || true
    LOG_INFO "Finish environment cleanup."
}

main $@
