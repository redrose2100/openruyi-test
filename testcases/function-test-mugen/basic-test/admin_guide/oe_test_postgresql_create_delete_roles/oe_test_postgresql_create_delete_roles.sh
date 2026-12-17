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
# @Desc      :   Postgresql create / delete roles
# ############################################
source ${OET_PATH}/libs/locallibs/common_lib.sh
function pre_test() {
    LOG_INFO "Start environment preparation."
    # firewalld only needs to be down for the duration of this run;
    # post_test restores the original state recorded here.
    ORIG_FIREWALLD_ACTIVE=$(systemctl is-active firewalld 2>/dev/null)
    ORIG_SELINUX_MODE=$(getenforce 2>/dev/null)
    systemctl stop firewalld
    setenforce 0
    groupadd postgres
    useradd -g postgres postgres
    echo ${NODE1_PASSWORD} | passwd --stdin postgres
    test -d /tmp/data || mkdir -p  /tmp/data
    chown -R postgres:postgres /tmp/data/
    DNF_INSTALL "postgresql-server selinux-tools"
    su - postgres -c "/usr/bin/initdb -D /tmp/data/"
    su - postgres -c "/usr/bin/pg_ctl -D /tmp/data/ -l /tmp/data/logfile start"
    pg_ctl_rc=$?
    # pg_ctl 起不来时原因只在 logfile 里（psql 随后只会报 socket 不存在）。
    [ ${pg_ctl_rc} -ne 0 ] && LOG_INFO "temporary cluster log: $(tail -n 40 /tmp/data/logfile 2>&1)"
    CHECK_RESULT ${pg_ctl_rc} 0 0 "the temporary PostgreSQL cluster should start"
    LOG_INFO "Environmental preparation is over."
}

function run_test() {
    LOG_INFO "[case-timing] start $(date +%s) $(date +%FT%T)"
    trap 'LOG_INFO "[case-timing] end $(date +%s) $(date +%FT%T) exit=$?"' EXIT
    LOG_INFO "Start executing testcase."
    /usr/bin/psql -U postgres >log <<EOF
CREATE ROLE roleexample1 LOGIN;
CREATE ROLE roleexample2 WITH LOGIN PASSWORD '123456';
\du
\q
EOF
    role_count=$(grep -iE "roleexample1|roleexample2" log | wc -l)
    test 2 -eq $role_count
    CHECK_RESULT $?
    su - postgres -c "createuser roleexample3"
    CHECK_RESULT $?
    /usr/bin/psql -U postgres >log <<EOF
\du
\q
EOF
    grep roleexample3 log
    CHECK_RESULT $?
    rm -rf log
    /usr/bin/psql -U postgres >log <<EOF
SELECT * from pg_roles where rolname='roleexample1';
DROP ROLE roleexample1;
\q
EOF
    grep -iE 'error|fail' log
    CHECK_RESULT $? 1
    grep roleexample1 log
    CHECK_RESULT $?
    rm -rf log
    /usr/bin/psql -U postgres >log <<EOF
ROP ROLE roleexample1;
\du
\q
EOF
    grep -iE 'error|fail' log
    CHECK_RESULT $? 1
    grep roleexample1 log
    CHECK_RESULT $? 1
    rm -rf log
    su - postgres -c "dropuser roleexample2"
    /usr/bin/psql -U postgres >log <<EOF
\du
\q
EOF
    grep -iE 'error|fail' log
    CHECK_RESULT $? 1
    grep roleexample2 log
    CHECK_RESULT $? 1
    LOG_INFO "End of testcase execution."
}

function post_test() {
    LOG_INFO "start environment cleanup."
    su - postgres -c "dropuser roleexample3"
    su - postgres -c "/usr/bin/pg_ctl -D /tmp/data/ -l /tmp/data/logfile stop"
    case "${ORIG_SELINUX_MODE:-}" in
    Enforcing) setenforce 1 ;;
    Permissive) setenforce 0 ;;
    *) LOG_WARN "Original selinux mode unknown, skip selinux restore." ;;
    esac
    if [ "${ORIG_FIREWALLD_ACTIVE}" = "active" ]; then
        systemctl start firewalld || LOG_WARN "Failed to restart firewalld to its original state."
    fi
    DNF_REMOVE
    userdel -r postgres
    groupdel postgres
    rm -rf /tmp/data log
    LOG_INFO "Finish environment cleanup."
}

main $@
