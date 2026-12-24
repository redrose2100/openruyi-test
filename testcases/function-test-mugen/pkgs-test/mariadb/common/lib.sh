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
# @Author    :   yangchenguang
# @Contact   :   yangchenguang@uniontech.com
# @Date      :   2022/08/12
# @License   :   Mulan PSL v2
# @Desc      :   mariadb common function
# #############################################

source "${OET_PATH}"/libs/locallibs/common_lib.sh

function mariadb_init() {
    if [ -d "/var/lib/mysql/mariadb" ]; then
	rm -rf /var/lib/mysql/mariadb
    fi
    DNF_INSTALL "mariadb"
    # 新装的 mariadb 不会自动初始化 /var/lib/mysql，直接 start 会
    # "control process exited with error code"；先建系统库（已初始化则跳过）。
    if [ ! -d /var/lib/mysql/mysql ]; then
        mariadb-install-db --user=mysql --datadir=/var/lib/mysql >/dev/null 2>&1
        CHECK_RESULT $? 0 0 "mariadb datadir initialization failed"
    fi
    if [ -f /etc/my.cnf ]; then
        mv /etc/my.cnf /etc/my.bak
    fi
    systemctl start mariadb
    CHECK_RESULT $? 0 0 "mariadb.service start failed"
    for _i in $(seq 1 30); do
        [ -S /run/mysql/mysql.sock ] && break
        sleep 1
    done
    mysqladmin -u root password '123456'
    mysql -uroot -hlocalhost -p123456 <<EOF
create database mariadb;
use mariadb;
create table testtable(id int(3), name char(8));
insert into testtable values('01','zhang');
quit
EOF
}

function mariadb_clear() {
    systemctl stop mariadb
    rm -rf /var/lib/mysql/*
    if [ -f /etc/my.bak ]; then
        mv -f /etc/my.bak /etc/my.cnf
    fi
    DNF_REMOVE	"mariadb"
}
