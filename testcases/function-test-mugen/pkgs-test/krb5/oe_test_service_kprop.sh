#!/usr/bin/bash

# Copyright (c) 2021. Huawei Technologies Co.,Ltd.ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more detaitest -f.

# #############################################
# @Author    :   huangrong
# @Contact   :   1820463064@qq.com
# @Date      :   2020/10/23
# @License   :   Mulan PSL v2
# @Desc      :   Test kpropd.service restart
# #############################################

source "../common/common_lib.sh"

function pre_test() {
    LOG_INFO "Start environmental preparation."
    DNF_INSTALL "krb5 hostname"
    host_name=$(hostname)
    # 只改 kdc/admin_server 不会设置 default_realm，kdb5_util 会报
    # "Configuration file does not specify default realm"，KDC 数据库建不出来，
    # kpropd.acl 也就没有来源。写一份自洽的最小配置并在 post_test 还原。
    cp -f /etc/krb5.conf /etc/krb5.conf.bak
    cat >/etc/krb5.conf <<KRB5CONF
[libdefaults]
 default_realm = NFS.SERVER.COM
 dns_lookup_realm = false
 dns_lookup_kdc = false
[realms]
 NFS.SERVER.COM = {
  kdc = nfs.server.com
  admin_server = nfs.server.com
 }
[domain_realm]
 .nfs.server.com = NFS.SERVER.COM
 nfs.server.com = NFS.SERVER.COM
KRB5CONF
    hostname nfs.server.com
    expect <<EOF
        set timeout 30
        spawn kdb5_util create -s
        expect {
            "master key:" {
                send "database\\r"
            }
        }
        expect {
            "master key to verify:" {
                send "database\\r"
            }
        }
        expect eof
EOF
    echo -e 'root\nroot' | kadmin.local -q 'addprinc root\admin'
    mv /var/kerberos/krb5kdc/kadm5.acl /var/kerberos/krb5kdc/kpropd.acl
    LOG_INFO "End of environmental preparation!"
}

function run_test() {
    LOG_INFO "Start testing..."
    test_execution kpropd.service
    test_reload kpropd.service
    LOG_INFO "Finish test!"
}

function post_test() {
    LOG_INFO "start environment cleanup."
    systemctl stop kpropd.service
    rm -rf /var/kerberos/krb5kdc/principal*
    if [ -f /var/kerberos/krb5kdc/kpropd.acl ]; then
        mv -f /var/kerberos/krb5kdc/kpropd.acl /var/kerberos/krb5kdc/kadm5.acl
    fi
    if [ -f /etc/krb5.conf.bak ]; then
        mv -f /etc/krb5.conf.bak /etc/krb5.conf
    fi
    hostname "${host_name}"
    DNF_REMOVE
    LOG_INFO "Finish environment cleanup!"
}

main "$@"
