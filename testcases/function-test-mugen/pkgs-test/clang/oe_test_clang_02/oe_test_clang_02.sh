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
    # 不补装 gcc：openRuyi 的 clang 子包缺少 gcc 依赖（llvm22.spec:188-194
    # 的注释与 Requires 不一致），补装会把打包缺陷掩盖成通过。
    DNF_INSTALL "clang clang-tools-extra binutils"
    LOG_INFO "Diagnostics: rpm -q gcc: $(rpm -q gcc 2>&1)"
    LOG_INFO "Diagnostics: gcc -print-file-name=crtbeginS.o: $(gcc -print-file-name=crtbeginS.o 2>&1)"
    LOG_INFO "Diagnostics: $(clang -v 2>&1 | grep -iE 'linker|gcc installation')"
    cp -r ../common ./tmp
    cd ./tmp || exit
    LOG_INFO "End to prepare the test environment."
}
function run_test() {
    LOG_INFO "Start to run test."
    clang -ftime-report test.c
    CHECK_RESULT $? 0 0 "clang -ftime-report test.c failed: rc=$?"
    clang -dump-raw-token test.c
    CHECK_RESULT $? 0 0 "clang -dump-raw-token test.c failed: rc=$?"
    clang test.c -fsyntax-only
    CHECK_RESULT $? 0 0 "clang test.c -fsyntax-only failed: rc=$?"
    clang++ -E test.c -o test.i
    CHECK_RESULT $? 0 0 "clang++ -E test.c -o test.i failed: rc=$?"
    test -f test.i
    CHECK_RESULT $? 0 0 "expected test.i to exist: $(ls -ld test.i 2>&1 | head -1)"
    clang++ -S test.i
    CHECK_RESULT $? 0 0 "clang++ -S test.i failed: rc=$?"
    clang++ -c test.s
    CHECK_RESULT $? 0 0 "clang++ -c test.s failed: rc=$?"
    clang++ -o test test.c
    CHECK_RESULT $? 0 0 "clang++ -o test test.c failed: rc=$?"
    test -f test
    CHECK_RESULT $? 0 0 "expected test to exist: $(ls -ld test 2>&1 | head -1)"
    clang-format test.c
    CHECK_RESULT $? 0 0 "clang-format test.c failed: rc=$?"
    LOG_INFO "End to run test."
}
function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf ./tmp
    DNF_REMOVE "$@"
    LOG_INFO "End to restore the test environment."
}
main "$@"
