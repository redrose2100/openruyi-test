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
# @Date      :   2023-08-29
# @License   :   Mulan PSL v2
# @Desc      :   Command test cg_merge
# ############################################
# TODO(developer): cg_merge 自 valgrind 3.21 起被上游标记为废弃（由 cg_annotate
# 取代），openRuyi 的 valgrind 3.27.0 仍保留该命令；用例保留但跳过，待 developer
# 判是否该删。

source "${OET_PATH}"/libs/locallibs/common_lib.sh
function pre_test() {
    LOG_INFO "Start environmental preparation."
    DNF_INSTALL "valgrind glibc-devel glibc-debuginfo gcc-c++"
    if cg_merge --help | grep Deprecated;then
        LOG_WARN "cg_merge is deprecated in valgrind 3.27.0, skipped"
        exit 255
    fi
    g++ -g -o valgrind_test ./common/valgrind_test_01.cpp
    LOG_INFO "End of environmental preparation!"
}

function run_test() {
    LOG_INFO "Diagnostics: rv64 cpu flags: $(grep -o 'rv64[a-z0-9_]*' /proc/cpuinfo 2>&1 | sort -u 2>&1)"
    LOG_INFO "Diagnostics: machine isa: $(grep -m1 '^isa' /proc/cpuinfo 2>&1)"
    LOG_INFO "Diagnostics: valgrind Tag_RISCV_arch: $(readelf -A "$(command -v valgrind)" 2>&1 | grep -i 'Tag_RISCV_arch' || echo none)"
    LOG_INFO "Diagnostics: rpm -q valgrind: $(rpm -q valgrind 2>&1)"
    LOG_INFO "Diagnostics: valgrind --version: $(valgrind --version 2>&1)"
    LOG_INFO "Start to run test."
    ### prepare cachegrind.out for testcase ###
    valgrind --tool=cachegrind ./valgrind_test
    CHECK_RESULT $? 0 0 "prepare cachegrind.out file fail"
    cg_merge -o result.txt cachegrind.out.*
    grep "valgrind_test" result.txt
    CHECK_RESULT $? 0 0 "execute cg_merge -o error" 
    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "start environment cleanup."
    rm -rf valgrind_test* cachegrind* result.txt
    DNF_REMOVE "$@"
    LOG_INFO "Finish environment cleanup!"
}
main "$@"
