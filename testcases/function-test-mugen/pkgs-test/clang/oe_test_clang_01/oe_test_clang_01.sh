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
    # 链接阶段 clang 需要 binutils 的 ld 与 glibc-devel 的 crt 目标文件。
    # 不补装 gcc：openRuyi 的 clang 子包缺少 gcc 依赖（llvm22.spec:188-194
    # 的注释与 Requires 不一致），补装会把打包缺陷掩盖成通过。
    DNF_INSTALL "clang binutils glibc-devel"
    LOG_INFO "Diagnostics: rpm -q gcc: $(rpm -q gcc 2>&1)"
    LOG_INFO "Diagnostics: gcc -print-file-name=crtbeginS.o: $(gcc -print-file-name=crtbeginS.o 2>&1)"
    LOG_INFO "Diagnostics: $(clang -v 2>&1 | grep -iE 'linker|gcc installation')"
    cp -r ../common ./tmp
    cd ./tmp
    LOG_INFO "End to prepare the test environment."
}
function run_test() {
    LOG_INFO "Start to run test."
    clang -ccc-print-phases test.c
    CHECK_RESULT $? 0 0 "clang -ccc-print-phases test.c failed: rc=$?"
    # 部分发行版的 clang 未编入 RewriteObjC action，此时跳过该步骤。
    if clang -rewrite-objc test.c 2>&1 | grep -q "not compiled in"; then
        LOG_WARN "clang does not provide the RewriteObjC action on this release, skip it."
    else
        clang -rewrite-objc test.c
        CHECK_RESULT $? 0 0 "clang -rewrite-objc test.c failed: rc=$?"
    fi
    clang -#\#\# test.c -o main
    CHECK_RESULT $? 0 0 "clang -#\#\# test.c -o main failed: rc=$?"
    clang -E test.c
    CHECK_RESULT $? 0 0 "clang -E test.c failed: rc=$?"
    clang -O3 -S -fobjc-arc -emit-llvm test.c -o test.ll
    CHECK_RESULT $? 0 0 "clang -O3 -S -fobjc-arc -emit-llvm test.c -o test.ll failed: rc=$?"
    test -f test.ll
    CHECK_RESULT $? 0 0 "expected test.ll to exist: $(ls -ld test.ll 2>&1 | head -1)"
    clang -fmodules -fsyntax-only -Xclang -ast-dump test.c
    CHECK_RESULT $? 0 0 "clang -fmodules -fsyntax-only -Xclang -ast-dump test.c failed: rc=$?"
    clang -fmodules -fsyntax-only -Xclang -dump-tokens test.c
    CHECK_RESULT $? 0 0 "clang -fmodules -fsyntax-only -Xclang -dump-tokens test.c failed: rc=$?"
    clang -S -fobjc-arc test.c -o test.s
    CHECK_RESULT $? 0 0 "clang -S -fobjc-arc test.c -o test.s failed: rc=$?"
    test -f test.s
    CHECK_RESULT $? 0 0 "expected test.s to exist: $(ls -ld test.s 2>&1 | head -1)"
    clang -fmodules -c test.c -o test.o
    CHECK_RESULT $? 0 0 "clang -fmodules -c test.c -o test.o failed: rc=$?"
    test -f test.o
    CHECK_RESULT $? 0 0 "expected test.o to exist: $(ls -ld test.o 2>&1 | head -1)"
    clang test.o -o test
    CHECK_RESULT $? 0 0 "clang test.o -o test failed: rc=$?"
    test -f test
    CHECK_RESULT $? 0 0 "expected test to exist: $(ls -ld test 2>&1 | head -1)"
    LOG_INFO "End to run test."
}
function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf ./tmp
    DNF_REMOVE
    LOG_INFO "End to restore the test environment."
}
main "$@"
