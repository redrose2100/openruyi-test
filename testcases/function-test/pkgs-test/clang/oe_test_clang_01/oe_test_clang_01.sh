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
source ${OET_PATH}/libs/locallibs/common_lib.sh
function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    # 链接阶段 clang 需要 binutils 的 ld、glibc-devel 的 crt 目标文件，以及 gcc
    # 及其依赖 libgcc 提供的 crtbeginS.o / libgcc_s。
    DNF_INSTALL "clang binutils glibc-devel gcc"
    gcc --version >/dev/null 2>&1
    CHECK_RESULT $? 0 0 "gcc is not available for the linking steps"
    link_ready=1
    crtbegin=$(gcc -print-file-name=crtbeginS.o)
    if [ ! -f "${crtbegin}" ]; then
        LOG_WARN "gcc does not provide crtbeginS.o (${crtbegin}), the linking steps are skipped."
        link_ready=0
    fi
    cp -r ../common ./tmp
    cd ./tmp
    LOG_INFO "End to prepare the test environment."
}
function run_test() {
    LOG_INFO "Start to run test."
    clang -ccc-print-phases test.c
    CHECK_RESULT $?
    # 部分发行版的 clang 未编入 RewriteObjC action，此时跳过该步骤。
    if clang -rewrite-objc test.c 2>&1 | grep -q "not compiled in"; then
        LOG_WARN "clang does not provide the RewriteObjC action on this release, skip it."
    else
        clang -rewrite-objc test.c
        CHECK_RESULT $?
    fi
    clang -#\#\# test.c -o main
    CHECK_RESULT $?
    clang -E test.c
    CHECK_RESULT $?
    clang -O3 -S -fobjc-arc -emit-llvm test.c -o test.ll
    CHECK_RESULT $?
    test -f test.ll
    CHECK_RESULT $?
    clang -fmodules -fsyntax-only -Xclang -ast-dump test.c
    CHECK_RESULT $?
    clang -fmodules -fsyntax-only -Xclang -dump-tokens test.c
    CHECK_RESULT $?
    clang -S -fobjc-arc test.c -o test.s
    CHECK_RESULT $?
    test -f test.s
    CHECK_RESULT $?
    clang -fmodules -c test.c -o test.o
    CHECK_RESULT $?
    test -f test.o
    CHECK_RESULT $?
    if [ "${link_ready}" -eq 1 ]; then
        clang test.o -o test
        CHECK_RESULT $?
        test -f test
        CHECK_RESULT $?
    else
        LOG_WARN "Skipped 'clang test.o -o test' because the linking toolchain is incomplete."
    fi
    LOG_INFO "End to run test."
}
function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf ./tmp
    DNF_REMOVE
    LOG_INFO "End to restore the test environment."
}
main "$@"
