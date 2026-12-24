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
# @Desc      :   Create User / View User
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
    LOG_INFO "Environmental preparation is over."
}

# NODE1_IPV4 会被写进 SQL（'userexample2'@'<地址>'）。这个地址必须真的配在本机上，
# 否则用例断言的是一个不属于本机的地址，失败时只会看到一句 grep 未命中。
# 先断言地址在本机地址表里，不可达/未配置就判红并打印 ip addr 与路由。
function assert_node1_address_local() {
    local found
    found=$(ip -o addr 2>&1 | grep -F "inet ${NODE1_IPV4}/")
    if [ -z "${found}" ]; then
        LOG_ERROR "NODE1_IPV4=${NODE1_IPV4} is not configured on this host."
        LOG_ERROR "this host addresses: $(ip -o addr 2>&1 | tr '\n' '|')"
        LOG_ERROR "this host routes: $(ip route 2>&1 | tr '\n' '|')"
        return 1
    fi
    LOG_INFO "NODE1_IPV4=${NODE1_IPV4} is configured on this host: ${found}"
    return 0
}

function run_test() {
    LOG_INFO "Start executing testcase."
    assert_node1_address_local
    CHECK_RESULT $? 0 0 "NODE1_IPV4 ${NODE1_IPV4} is not a local address, the user host in the SQL would be wrong"
    # 原来用 expect 驱动交互式 mysql，命令与提示符的配对只靠 "Maria*"，一旦配对
    # 错位就什么都不执行，且 expect 恒返回 0。改成 -e 非交互执行，SQL 的报错直接
    # 出现在失败消息里；查询也改用 User,Host（PASSWORD 列在新版 MariaDB 已移除）。
    mysql_create=$(mysql -u root -p"${NODE1_PASSWORD}" -e "CREATE USER 'userexample1'@'localhost' IDENTIFIED BY '123456'; CREATE USER 'userexample2'@'${NODE1_IPV4}' IDENTIFIED BY '123456';" 2>&1)
    CHECK_RESULT $? 0 0 "creating userexample1@localhost and userexample2@${NODE1_IPV4} failed: $(printf '%s' "${mysql_create}" | tr '\n' '|')"
    mysql_grants=$(mysql -u root -p"${NODE1_PASSWORD}" -e "SHOW GRANTS FOR 'userexample1'@'localhost';" 2>&1)
    printf '%s\n' "${mysql_grants}" >testlog
    grep "GRANT USAGE ON" testlog | grep userexample1 | grep localhost
    CHECK_RESULT $? 0 0 "SHOW GRANTS FOR userexample1@localhost does not report GRANT USAGE ON ... TO userexample1@localhost: $(tr '\n' '|' <testlog)"
    mysql_users=$(mysql -u root -p"${NODE1_PASSWORD}" -e "SELECT User,Host FROM mysql.user;" 2>&1)
    printf '%s\n' "${mysql_users}" >>testlog
    grep userexample1 testlog | grep localhost
    CHECK_RESULT $? 0 0 "userexample1@localhost is missing from mysql.user: $(printf '%s' "${mysql_users}" | tr '\n' '|')"
    grep userexample2 testlog | grep "${NODE1_IPV4}"
    CHECK_RESULT $? 0 0 "userexample2@${NODE1_IPV4} is missing from mysql.user: $(printf '%s' "${mysql_users}" | tr '\n' '|')"
    LOG_INFO "End of testcase execution."
}

function post_test() {
    LOG_INFO "start environment cleanup."
    expect -c "
    set timeout 10
    spawn mysql -u root -p
    expect {
        \"Enter*\" { send \"${NODE1_PASSWORD}\r\";
        expect \"Maria*\" { send \"DROP USER 'userexample1'@'localhost';\r\"}
        expect \"Maria*\" { send \"DROP USER 'userexample2'@'${NODE1_IPV4}';\r\"}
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
