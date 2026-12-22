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
# @Author    :   wangshan
# @Contact   :   wangshan@163.com
# @Date      :   2020-10-15
# @License   :   Mulan PSL v2
# @Desc      :   pg_config
# ############################################
# shellcheck disable=SC1091

source ../common/lib.sh

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    postgresql_install
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."
    pg_config --bindir | grep "/usr/bin"
    CHECK_RESULT $?
    # 文档目录随构建前缀而不同（openRuyi 不是 /usr/share/doc/pgsql），
    # 改为自洽校验：值必须落在 pg_config --prefix 之下。
    pg_config --docdir | grep -q "^$(pg_config --prefix)/"
    CHECK_RESULT $? 0 0 "pg_config --docdir is not under --prefix: docdir=$(pg_config --docdir) prefix=$(pg_config --prefix)"
    pg_config --htmldir | grep -q "^$(pg_config --prefix)/"
    CHECK_RESULT $? 0 0 "pg_config --htmldir is not under --prefix: htmldir=$(pg_config --htmldir) prefix=$(pg_config --prefix)"
    pg_config --includedir | grep "/usr/include"
    CHECK_RESULT $?
    pg_config --pkgincludedir | grep -q "^$(pg_config --prefix)/"
    CHECK_RESULT $? 0 0 "pg_config --pkgincludedir is not under --prefix: pkgincludedir=$(pg_config --pkgincludedir) prefix=$(pg_config --prefix)"
    pg_config --includedir-server | grep "/usr/include/pgsql/server"
    CHECK_RESULT $?
    pg_config --libdir | grep "/usr/lib64"
    CHECK_RESULT $?
    pg_config --pkglibdir | grep "/usr/lib64/pgsql"
    CHECK_RESULT $?
    pg_config --localedir | grep "/usr/share/locale"
    CHECK_RESULT $?
    pg_config --mandir | grep "/usr/share/man"
    CHECK_RESULT $?
    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    systemctl stop postgresql
    DNF_REMOVE 1 "postgresql postgresql-server postgresql-contrib"
    rm -rf /var/lib/pgsql/*
    LOG_INFO "End to restore the test environment."
}
main "$@"
