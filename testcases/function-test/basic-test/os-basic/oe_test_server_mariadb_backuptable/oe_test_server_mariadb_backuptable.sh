#!/usr/bin/bash

# Copyright (c) 2021. Huawei Technologies Co.,Ltd.ALL rights reserved.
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
# @Date      :   2020-4-9
# @License   :   Mulan PSL v2
# @Desc      :   Use mysqldump to back up a set of tables from a database
# #############################################

source ${OET_PATH}/libs/locallibs/common_lib.sh
function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    DNF_INSTALL "mariadb"
    systemctl stop mariadb.service 2>/dev/null || true
    rm -rf /var/lib/mysql/*
    # 清空数据目录后必须重新初始化，否则不存在 mysql 系统库。
    mkdir -p /var/lib/mysql
    chown -R mysql:mysql /var/lib/mysql
    mariadb-install-db --user=mysql --datadir=/var/lib/mysql >/dev/null
    systemctl start mariadb.service
    for _i in $(seq 1 30); do
        mysqladmin ping --silent >/dev/null 2>&1 && break
        sleep 1
    done
    systemctl status mariadb.service | grep running || exit 1
    mysqladmin -uroot password ${NODE1_PASSWORD}
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."
    expect -c "
            set timeout 30
            log_file testlog
            spawn mysql -u root -p
            expect {
                \"Enter password:\" {send \"${NODE1_PASSWORD}\r\";
                expect \"MariaDB*\" {send \"show databases;\r\"}
                expect \"MariaDB*\" {send \"use mysql;\r\"}
                expect \"MariaDB *mysql]*\" {send \"show tables;\r\"}
                expect \"MariaDB *mysql]*\" {send \"exit\r\"}}
            }
    expect eof
    "
    expect -c "
            set timeout 30
            log_file testlog
            spawn mysqldump -u root -p mysql event -r /home/event1.sql
    	    expect {
                \"Enter password:\" {send \"${NODE1_PASSWORD}\r\"}
    	    }
    expect eof
    "
    grep -iE 'error|fail|while executing' testlog
    CHECK_RESULT $? 1
    find /home/event1.sql
    CHECK_RESULT $?
    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    systemctl stop mariadb.service 2>/dev/null || true
    rm -rf /home/event1.sql testlog
    DNF_REMOVE
    LOG_INFO "End to restore the test environment."
}

main $@
