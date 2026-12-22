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
# @Desc      :   pg_waldump
# ############################################
# shellcheck disable=SC1091

source ../common/lib.sh

function waldump_expect_rmgr() {
    local out rc
    # pg_controldata 不带 -D 时只认 PGDATA 环境变量，postgres 用户的登录环境里
    # 没有该变量，取到的 checkpoint/WAL 会是空串；pg_waldump 默认也不去
    # /var/lib/pgsql/data/pg_wal 找 WAL，故这里把数据目录固定传给两者。
    out=$(su - postgres -c "pg_waldump -p /var/lib/pgsql/data/pg_wal ${WALfile} $*" 2>&1)
    rc=$?
    printf '%s\n' "${out}" | grep "rmgr"
    CHECK_RESULT $? 0 0 "pg_waldump $* failed: rc=${rc} output=${out}"
}

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    postgresql_install
    controldata=$(su - postgres -c "pg_controldata -D /var/lib/pgsql/data")
    checkpoint=$(printf '%s\n' "${controldata}" | grep "Latest checkpoint location:" | awk '{printf $4}')
    WALfile=$(printf '%s\n' "${controldata}" | grep "Latest checkpoint's REDO WAL file:" | awk '{printf $6}')
    [ -n "${checkpoint}" ] && [ -n "${WALfile}" ]
    CHECK_RESULT $? 0 0 "pg_controldata returned no checkpoint/WAL file: checkpoint='${checkpoint}' wal_file='${WALfile}' raw='${controldata}'"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."
    waldump_expect_rmgr -n 3 -b
    waldump_expect_rmgr -s ${checkpoint} -n 3
    waldump_expect_rmgr -f -s ${checkpoint} -n 3
    waldump_expect_rmgr -n 3
    waldump_expect_rmgr -n 1
    waldump_expect_rmgr -r Heap -n 3
    pg_waldump -V | grep "(PostgreSQL)"
    CHECK_RESULT $?
    pg_waldump -? | grep "Usage:"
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
