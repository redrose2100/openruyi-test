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
# @Desc      :   postgres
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
    # openRuyi 的 postgresql.spec 声明了 Source3 postgresql-bashprofile 却从未安装，
    # postgres 用户没有 PGDATA，pg_ctl/postgres 直接报 "no database directory
    # specified and environment variable PGDATA unset"；用例自己传入数据目录，
    # 不依赖发行版 profile。
    local pgdata=/var/lib/pgsql/data
    su - postgres -c "postgres -D ${pgdata} -B 150MB &"
    CHECK_RESULT $?
    su - postgres -c "pg_ctl -D ${pgdata} status" | grep "running (PID"
    CHECK_RESULT $?
    su - postgres -c "pg_ctl -D ${pgdata} stop"
    CHECK_RESULT $?
    su - postgres -c "postgres -D ${pgdata} -c shared_buffers=150MB &"
    CHECK_RESULT $?
    su - postgres -c "pg_ctl -D ${pgdata} status" | grep "running (PID"
    CHECK_RESULT $?
    su - postgres -c "pg_ctl -D ${pgdata} stop"
    CHECK_RESULT $?
    su - postgres -c "postgres -D ${pgdata} -C shared_buffers"
    CHECK_RESULT $?
    su - postgres -c "postgres -D ${pgdata} -d 3 &"
    CHECK_RESULT $?
    su - postgres -c "pg_ctl -D ${pgdata} status" | grep "running (PID"
    CHECK_RESULT $?
    su - postgres -c "pg_ctl -D ${pgdata} stop"
    CHECK_RESULT $?
    su - postgres -c "postgres -D ${pgdata} &"
    CHECK_RESULT $?
    su - postgres -c "pg_ctl -D ${pgdata} status" | grep "running (PID"
    CHECK_RESULT $?
    su - postgres -c "pg_ctl -D ${pgdata} stop"
    CHECK_RESULT $?
    su - postgres -c "postgres -D ${pgdata} -e &"
    CHECK_RESULT $?
    su - postgres -c "pg_ctl -D ${pgdata} status" | grep "running (PID"
    CHECK_RESULT $?
    su - postgres -c "pg_ctl -D ${pgdata} stop -t 5"
    CHECK_RESULT $?
    su - postgres -c "postgres -D ${pgdata} -F &"
    CHECK_RESULT $?
    su - postgres -c "pg_ctl -D ${pgdata} status" | grep "running (PID"
    CHECK_RESULT $?
    su - postgres -c "pg_ctl -D ${pgdata} stop"
    CHECK_RESULT $?
    su - postgres -c "postgres -D ${pgdata} -h 127.0.0.1 &"
    CHECK_RESULT $?
    su - postgres -c "pg_ctl -D ${pgdata} status" | grep "running (PID"
    CHECK_RESULT $?
    su - postgres -c "pg_ctl -D ${pgdata} stop"
    CHECK_RESULT $?
    su - postgres -c "postgres -D ${pgdata} -i &"
    CHECK_RESULT $?
    su - postgres -c "pg_ctl -D ${pgdata} status" | grep "running (PID"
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
