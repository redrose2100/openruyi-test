#!/usr/bin/bash

# Copyright (c) 2021. Huawei Technologies Co.,Ltd.ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.
####################################
#@Author    	:   guochenyang
#@Contact   	:   377012421@qq.com
#@Date      	:   2020-10-10 09:30:43
#@License       :   Mulan PSL v2
#@Desc      	:   verification clang‘s command
#####################################
source "${OET_PATH}/libs/locallibs/common_lib.sh"
function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    # 链接阶段需要 binutils 的 ld、glibc-devel 的 crt 目标文件，以及 gcc
    # 及其依赖 libgcc 提供的 crtbeginS.o / libgcc_s。
    DNF_INSTALL "clang clang-tools-extra binutils glibc-devel gcc"
    gcc --version >/dev/null 2>&1
    CHECK_RESULT $? 0 0 "gcc is not available for the linking steps"
    link_ready=1
    crtbegin=$(gcc -print-file-name=crtbeginS.o)
    if [ ! -f "${crtbegin}" ]; then
        LOG_WARN "gcc does not provide crtbeginS.o (${crtbegin}), the linking steps are skipped."
        link_ready=0
    fi
    cp -r ../common ./tmp
    cd ./tmp || exit
    LOG_INFO "End to prepare the test environment."
}
function run_test() {
    LOG_INFO "Start to run test."
    clang -ftime-report test.c
    CHECK_RESULT $?
    clang -dump-raw-token test.c
    CHECK_RESULT $?
    clang test.c -fsyntax-only
    CHECK_RESULT $?
    clang++ -E test.c -o test.i
    CHECK_RESULT $?
    test -f test.i
    CHECK_RESULT $?
    clang++ -S test.i
    CHECK_RESULT $?
    clang++ -c test.s
    CHECK_RESULT $?
    if [ "${link_ready}" -eq 1 ]; then
        clang++ -o test test.c
        CHECK_RESULT $?
        test -f test
        CHECK_RESULT $?
    else
        LOG_WARN "Skipped 'clang++ -o test test.c' because the linking toolchain is incomplete."
    fi
    clang-format test.c
    CHECK_RESULT $?
    LOG_INFO "End to run test."
}
function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf ./tmp
    DNF_REMOVE "$@"
    LOG_INFO "End to restore the test environment."
}
main "$@"
