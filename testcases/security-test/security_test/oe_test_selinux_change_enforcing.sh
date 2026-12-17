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
# @Author    :   huyahui
# @Contact   :   huyahui8@163.com
# @modify    :   wangxiaoya@qq.com
# @Date      :   2022/05/12
# @License   :   Mulan PSL v2
# @Desc      :   Permanently change to mandatory mode
# #############################################

source "$OET_PATH/libs/locallibs/common_lib.sh"
function pre_test() {
    LOG_INFO "Start environmental preparation."
    DNF_INSTALL "libselinux audit httpd" 2
    # 节点1 需预装 openssh-clients，否则 SSH_CMD 的 expect 包装会报
    # couldn't execute "ssh": no such file or directory
    DNF_INSTALL "openssh-clients"
    # 节点2 需 selinux-tools 提供 setenforce/getenforce
    DNF_INSTALL "selinux-tools" 2
    SSH_CMD "cp /etc/selinux/config /etc/selinux/config-bak" "${NODE2_IPV4}" "${NODE2_PASSWORD}" "${NODE2_USER}"
    SSH_CMD "cp /etc/httpd/conf/httpd.conf /etc/httpd/conf/httpd.conf.bak" "${NODE2_IPV4}" "${NODE2_PASSWORD}" "${NODE2_USER}"
    LOG_INFO "selinux-probe: cmdline: $(cat /proc/cmdline)"
    LOG_INFO "selinux-probe: /sys/fs/selinux: $(ls -ld /sys/fs/selinux 2>&1)"
    LOG_INFO "selinux-probe: getenforce: $(getenforce 2>&1)"
    LOG_INFO "selinux-probe: policy packages: $(dnf list 'selinux-policy*' 2>&1 | head -20 | tr '\n' '|')"
    SSH_CMD "setenforce 1" "${NODE2_IPV4}" "${NODE2_PASSWORD}" "${NODE2_USER}"
    SSH_CMD "getenforce | grep Disabled" "${NODE2_IPV4}" "${NODE2_PASSWORD}" "${NODE2_USER}" && exit 255
    LOG_INFO "End of environmental preparation!"
}

function run_test() {
    LOG_INFO "Start executing testcase."
    SSH_CMD "echo 'SELINUX=enforcing
SELINUXTYPE=targeted'>/etc/selinux/config" "${NODE2_IPV4}" "${NODE2_PASSWORD}" "${NODE2_USER}"
    SLEEP_WAIT 1
    SSH_CMD "reboot &" "${NODE2_IPV4}" "${NODE2_PASSWORD}" "${NODE2_USER}"
    REMOTE_REBOOT_WAIT 2 60
    SSH_CMD "setsebool -P nfs_export_all_rw off;setsebool -P nfs_export_all_rw on" "${NODE2_IPV4}" "${NODE2_PASSWORD}" "${NODE2_USER}"
    SSH_CMD "sed -i 's|Listen 80|Listen 1924|' /etc/httpd/conf/httpd.conf" "${NODE2_IPV4}" "${NODE2_PASSWORD}" "${NODE2_USER}"
    SSH_CMD "systemctl restart httpd" "${NODE2_IPV4}" "${NODE2_PASSWORD}" "${NODE2_USER}"
    SLEEP_WAIT 10
    SSH_CMD "ausearch -m AVC,USER_AVC,SELINUX_ERR,USER_SELINUX_ERR -ts today>/tmp/log.log 2>&1 &" "${NODE2_IPV4}" "${NODE2_PASSWORD}" "${NODE2_USER}"
    CHECK_RESULT $?
    SSH_CMD "grep AVC /tmp/log.log" "${NODE2_IPV4}" "${NODE2_PASSWORD}" "${NODE2_USER}"
    CHECK_RESULT $?
    SSH_CMD "dmesg | grep SELinux" "${NODE2_IPV4}" "${NODE2_PASSWORD}" "${NODE2_USER}"
    CHECK_RESULT $?
    LOG_INFO "Finish testcase execution."
}

function post_test() {
    LOG_INFO "start environment cleanup."
    SSH_CMD "cp /etc/httpd/conf/httpd.conf.bak /etc/httpd/conf/httpd.conf" "${NODE2_IPV4}" "${NODE2_PASSWORD}" "${NODE2_USER}"
    SSH_CMD "mv -f /etc/selinux/config-bak /etc/selinux/config" "${NODE2_IPV4}" "${NODE2_PASSWORD}" "${NODE2_USER}"
    SSH_CMD "rm -rf /tmp/log.log" "${NODE2_IPV4}" "${NODE2_PASSWORD}" "${NODE2_USER}"
    SSH_CMD "reboot &" "${NODE2_IPV4}" "${NODE2_PASSWORD}" "${NODE2_USER}"
    REMOTE_REBOOT_WAIT 2 60
    LOG_INFO "Finish environment cleanup!"
}
main "$@"
