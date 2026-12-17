#!/usr/bin/bash

# Copyright (c) 2023. Huawei Technologies Co.,Ltd.ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.

# #############################################
# @Author    :   jiangchenyang
# @Contact   :   jiangcy1129@163.com
# @Date      :   2023-08-10
# @License   :   Mulan PSL v2
# @Desc      :   Command test valgrind
# ############################################

source "${OET_PATH}"/libs/locallibs/common_lib.sh
function pre_test() {
    LOG_INFO "Start environmental preparation."
    DNF_INSTALL "valgrind glibc-devel glibc-debuginfo gcc-c++"
    g++ -g -o valgrind_test ./common/valgrind_test_02.cpp
    g++ -g -o valgrind_test_fork ./common/valgrind_test_04.cpp
    LOG_INFO "End of environmental preparation!"
}

function run_test() {
    LOG_INFO "[case-timing] start $(date +%s) $(date +%FT%T)"
    trap 'LOG_INFO "[case-timing] end $(date +%s) $(date +%FT%T) exit=$?"' EXIT
    LOG_INFO "Diagnostics: rv64 cpu flags: $(grep -o 'rv64[a-z0-9_]*' /proc/cpuinfo 2>&1 | sort -u 2>&1)"
    LOG_INFO "Diagnostics: machine isa: $(grep -m1 '^isa' /proc/cpuinfo 2>&1)"
    LOG_INFO "Diagnostics: valgrind Tag_RISCV_arch: $(readelf -A "$(command -v valgrind)" 2>&1 | grep -i 'Tag_RISCV_arch' || echo none)"
    LOG_INFO "Diagnostics: rpm -q valgrind: $(rpm -q valgrind 2>&1)"
    LOG_INFO "Diagnostics: valgrind --version: $(valgrind --version 2>&1)"
    LOG_INFO "Start to run test."
    valgrind --leak-check=full --malloc-fill=0xAA ./valgrind_test
    CHECK_RESULT $? 0 0 "execute valgrind --malloc-fill error"
    valgrind --leak-check=full --free-fill=0xAA ./valgrind_test
    CHECK_RESULT $? 0 0 "execute valgrind --free-fill error"
    valgrind --log-fd=2 ./valgrind_test_fork > valgrind_test.log
    grep "This is standard output" valgrind_test.log
    CHECK_RESULT $? 0 0 "execute valgrind --log-fd error"
    valgrind --log-file=valgrind_test.log ./valgrind_test_fork
    grep "HEAP SUMMARY" valgrind_test.log
    CHECK_RESULT $? 0 0 "execute valgrind --log-file error"
    valgrind --log-socket=127.0.0.1 ./valgrind_test_fork > valgrind_test.log 2>&1
    grep "logging server '127.0.0.1'" valgrind_test.log
    CHECK_RESULT $? 0 0 "execute valgrind --log-socket error"
    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "start environment cleanup."
    rm -rf valgrind_test* xtleak.kcg.*
    DNF_REMOVE "$@"
    LOG_INFO "Finish environment cleanup!"
}
main "$@"
