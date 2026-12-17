#!/usr/bin/bash

# Copyright (c) 2023. Huawei Technologies Co.,Ltd.ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.

# #######################################################
# @Author    :   sunqingwei
# @Contact   :   sunqingwei@uniontech.com
# @Date      :   2023/04/03
# @License   :   Mulan PSL v2
# @Desc      :   Test test gdb recovery database 
# #######################################################

source "../common/common_lib.sh"

function pre_test() {
    LOG_INFO "Start environmental preparation."
    DNF_INSTALL "gdbm gdbm-devel" >/tmp/gdbm_dnf.out 2>&1
    gdbm_dnf_rc=$?
    LOG_INFO "Diagnostics: dnf install gdbm gdbm-devel rc=${gdbm_dnf_rc}: $(cat /tmp/gdbm_dnf.out)"
    LOG_INFO "Diagnostics: dnf repolist --all: $(dnf repolist --all 2>&1)"
    LOG_INFO "Diagnostics: dnf repoquery --duplicates: $(dnf repoquery --duplicates 2>&1)"
    LOG_INFO "Diagnostics: repo files: $(cat /etc/yum.repos.d/*.repo 2>&1 | grep -E '^\[|baseurl|enabled')"
    LOG_INFO "Diagnostics: rpm -q gdbm gdbm-devel: $(rpm -q gdbm gdbm-devel 2>&1)"
    LOG_INFO "Diagnostics: dnf list --showduplicates gdbm: $(dnf list --showduplicates gdbm 2>&1)"
    mkdir /tmp/test
    cd /tmp/test
    gdbmtool -n test.gdbm <<EOF
store 1 "ut00001"
quit
EOF
    LOG_INFO "End of environmental preparation!"
}

function run_test() {
    LOG_INFO "[case-timing] start $(date +%s) $(date +%FT%T)"
    trap 'LOG_INFO "[case-timing] end $(date +%s) $(date +%FT%T) exit=$?"' EXIT
    LOG_INFO "Start to run test."
    gdbm_dump test.gdbm test.dump
    test -e test.dump
    CHECK_RESULT $? 0 0 "Generation failure 1"
    rm -f test.gdbm
    test -e test.gdbm
    CHECK_RESULT $? 0 1 "Delete failure"
    gdbm_load test.dump test123.gdbm
    test -e test123.gdbm
    CHECK_RESULT $? 0 0 "Generation failure 2"
    expect <<-END
    spawn gdbmtool test123.gdbm
    log_file log.txt
    expect "gdbmtool"
    send "l\\n"
    expect "gdbmtool"
    send "quit\\n"
    expect eof
    exit
END
    grep '1 ut00001' log.txt
    CHECK_RESULT $? 0 0 "Recovery failure"
    LOG_INFO "End of the test."
}

function post_test() {
    LOG_INFO "start environment cleanup."
    DNF_REMOVE
    rm -rf /tmp/test
    LOG_INFO "Finish environment cleanup!"
}

main "$@"
