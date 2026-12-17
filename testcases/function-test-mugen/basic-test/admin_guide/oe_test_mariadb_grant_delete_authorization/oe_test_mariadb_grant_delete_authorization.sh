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
# @Date      :   2020.4.27
# @License   :   Mulan PSL v2
# @Desc      :   User authorization / delete user permissions
# ############################################
source "${OET_PATH}"/libs/locallibs/common_lib.sh
function pre_test() {
    LOG_INFO "Start environment preparation."
    # firewalld only needs to be down for the duration of this run;
    # post_test restores the original state recorded here.
    ORIG_FIREWALLD_ACTIVE=$(systemctl is-active firewalld 2>/dev/null)
    ORIG_SELINUX_MODE=$(getenforce 2>/dev/null)
    systemctl stop firewalld
    
    setenforce 0
    groupadd mysql
    useradd -g mysql mysql
    echo "${NODE1_PASSWORD}" | passwd --stdin mysql
    
    test -d /data/mariadb || mkdir -p /data/mariadb
    cd /data/mariadb || exit
    mkdir data tmp run log
    chown -R mysql:mysql /data
    chown -R mysql:mysql /var/log/mariadb/
    cd - || exit
    rm -rf /var/lib/mysql/*
    DNF_INSTALL "mariadb selinux-tools"
    # datadir 被清空后必须先初始化，否则 mariadb 以空 datadir 启动失败。
    if command -v mariadb-install-db >/dev/null 2>&1; then
        mariadb-install-db --user=mysql --datadir=/var/lib/mysql
    else
        mysql_install_db --user=mysql --datadir=/var/lib/mysql
    fi
    if [ $? -ne 0 ]; then
        LOG_ERROR "mariadb datadir initialization failed"
        journalctl -u mariadb -n 100 --no-pager
        systemctl cat mariadb
        exit 1
    fi
    systemctl start mariadb
    if [ $? -ne 0 ]; then
        LOG_ERROR "mariadb failed to start after datadir initialization"
        journalctl -u mariadb -n 100 --no-pager
        systemctl cat mariadb
        exit 1
    fi
    SLEEP_WAIT 3
    mysqladmin -uroot password "${NODE1_PASSWORD}"
    expect -c "
    set timeout 10
    log_file testlog
    spawn mysql -u root -p
    expect {
        \"Enter*\" { send \"${NODE1_PASSWORD}\r\";
        expect \"Maria*\" { send \"CREATE USER 'userexample'@'localhost' IDENTIFIED BY '123456';\r\"}
        expect \"Maria*\" { send \"SELECT USER,HOST,PASSWORD FROM mysql.user;\r\"}
        expect \"Maria*\" { send \"exit\r\"}
}
}
expect eof
    "
    grep "SELECT USER" -A 10 testlog | grep -w userexample | grep localhost
    rm -rf testlog
    LOG_INFO "Environmental preparation is over."
}

function run_test() {
    LOG_INFO "Start executing testcase."
    expect -c "
    set timeout 10
    log_file testlog
    spawn mysql -u root -p
    expect {
        \"Enter*\" { send \"${NODE1_PASSWORD}\r\";
        expect \"Maria*\" { send \"GRANT SELECT,INSERT ON *.* TO 'userexample'@'localhost';\r\"}
        expect \"Maria*\" { send \"SHOW GRANTS FOR 'userexample'@'localhost';\r\"}
        expect \"Maria*\" { send \"exit\r\"}
}
}
expect eof
    "
    grep "SHOW GRANTS FOR" -A 10 testlog | grep -w userexample | grep localhost | grep SELECT | grep INSERT
    CHECK_RESULT $?
    rm -rf testlog
    expect -c "
    set timeout 10
    log_file testlog
    spawn mysql -u root -p
    expect {
        \"Enter*\" { send \"${NODE1_PASSWORD}\r\";
	    expect \"Maria*\" { send \"REVOKE INSERT ON *.* FROM 'userexample'@'localhost';\r\"}
        expect \"Maria*\" { send \"SHOW GRANTS FOR 'userexample'@'localhost';\r\"}
        expect \"Maria*\" { send \"exit\r\"}
}
}
expect eof
    "
    CHECK_RESULT $?
    grep "SHOW GRANTS FOR" -A 10 testlog | grep -w userexample | grep localhost | grep SELECT
    CHECK_RESULT $?
    grep "SHOW GRANTS FOR" -A 10 testlog | grep -w userexample | grep localhost | grep SELECT | grep INSERT
    CHECK_RESULT $? 1
    LOG_INFO "End of testcase execution."
}

function post_test() {
    LOG_INFO "start environment cleanup."
    expect -c "
    set timeout 10
    spawn mysql -u root -p
    expect {
        \"Enter*\" { send \"${NODE1_PASSWORD}\r\";
        expect \"Maria*\" { send \"DROP USER 'userexample'@'localhost';\r\"}
        expect \"Maria*\" { send \"exit\r\"}
}
}
expect eof
    "
    case "${ORIG_SELINUX_MODE:-}" in
    Enforcing) setenforce 1 ;;
    Permissive) setenforce 0 ;;
    *) LOG_WARN "Original selinux mode unknown, skip selinux restore." ;;
    esac
    if [ "${ORIG_FIREWALLD_ACTIVE}" = "active" ]; then
        systemctl start firewalld || LOG_WARN "Failed to restart firewalld to its original state."
    fi
    DNF_REMOVE "$@"
    userdel -rf mysql
    groupdel mysql
    rm -rf testlog data tmp run log
    LOG_INFO "Finish environment cleanup."
}

main "$@"
