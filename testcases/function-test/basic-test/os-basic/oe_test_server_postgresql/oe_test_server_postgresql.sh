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
# @Date      :   2020.4.27
# @License   :   Mulan PSL v2
# @Desc      :   Install PostgreSQL
# ############################################

source ${OET_PATH}/libs/locallibs/common_lib.sh
function pre_test() {
    LOG_INFO "Start environment preparation."
    userdel -r postgres
    DNF_REMOVE postgresql-server
    DNF_INSTALL postgresql-server
    LOG_INFO "Environmental preparation is over."
}

function run_test() {
    LOG_INFO "Start executing testcase."
    rm -rf /var/lib/pgsql/data
    PG_INIT=$(command -v initdb)
    if [ -z "$PG_INIT" ]; then
        LOG_ERROR "initdb not found"
        exit 255
    fi
    getent group postgres >/dev/null 2>&1 || groupadd postgres
    id postgres >/dev/null 2>&1 || useradd -g postgres postgres
    install -d -m 0755 -o postgres -g postgres /var/lib/pgsql
    install -d -m 0700 -o postgres -g postgres /var/lib/pgsql/data
    su postgres -c "$PG_INIT -D /var/lib/pgsql/data -A trust"
    CHECK_RESULT $?

    if systemctl list-unit-files | grep -q '^postgresql-14'; then
        PG_SVC=postgresql-14
    else
        PG_SVC=postgresql
    fi
    systemctl start $PG_SVC
    CHECK_RESULT $?
    for _i in $(seq 1 30); do
        su postgres -c "pg_isready -q" && break
        sleep 1
    done
    systemctl status $PG_SVC | grep running
    CHECK_RESULT $?
    LOG_INFO "End of testcase execution."
}

function post_test() {
    LOG_INFO "start environment cleanup."
    DNF_REMOVE
    userdel -r postgres
    LOG_INFO "Finish environment cleanup."
}

main $@
