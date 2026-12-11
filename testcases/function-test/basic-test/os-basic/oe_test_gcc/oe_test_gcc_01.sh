#!/usr/bin/bash
# Copyright (c) 2023 Huawei Technologies Co.,Ltd.ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.

# #############################################
# @Author    :   zuohanxu
# @Contact   :   zuohanxu@uniontech.com
# @Date      :   2023.4.19
# @License   :   Mulan PSL v2
# @Desc      :   File system common command test-gcc
# ############################################

source "$OET_PATH/libs/locallibs/common_lib.sh"

function pre_test(){
    LOG_INFO "Start environment preparation."
    DNF_INSTALL "gcc"
    rm -rf /tmp/gcc_test
    mkdir -p /tmp/gcc_test
    lang="$LANG"
    old_lc_all=${LC_ALL-}
    # Use a fixed locale so the diagnostic quoting is stable across images.
    export LANG=C
    export LC_ALL=C
    LOG_INFO "End of environmental preparation!"
}

function run_test() {
    cat > main.c << EOF
#include<stdio.h>
int main(void)
{
  // Print the string
   int i;
   printf("\n The Geek Stuff [%d]\n", i);
   return 0;
}
EOF
    gcc -O2 -Wall main.c -o main >/tmp/gcc_test/log1 2>&1
    grep -E "warning: .*uninitialized" /tmp/gcc_test/log1
    CHECK_RESULT $? 0 0 "Warning display failure"
    gcc -O2 -Wall -Werror main.c -o main >/tmp/gcc_test/log2 2>&1
    grep -E "error: .*uninitialized" /tmp/gcc_test/log2
    CHECK_RESULT $? 0 0 "Error display failure"
    ./main
    gcc -O2 -save-temps main.c >/tmp/gcc_test/log3 2>&1
    grep -E "warning: .*uninitialized" /tmp/gcc_test/log3
    gcc -O2 -save-temps main.c
    test -f a.out
    CHECK_RESULT $? 0 0 "a.out does not exist"
    for ext in i s o; do
        if [ -f "main.${ext}" ] || [ -f "a-main.${ext}" ]; then
            LOG_INFO "intermediate file ${ext} exists"
        else
            CHECK_RESULT 1 0 0 "intermediate file ${ext} does not exist"
        fi
    done
    gcc -Wall -v main.c -o main >/tmp/gcc_test/log4 2>&1
    grep "gcc version" /tmp/gcc_test/log4
    CHECK_RESULT $? 0 0 "gcc version not found"
}

function post_test() {
    LOG_INFO "start environment cleanup."
    LANG=$lang
    if [ -n "${old_lc_all}" ]; then
        export LC_ALL="${old_lc_all}"
    else
        unset LC_ALL
    fi
    rm -rf /tmp/gcc_test
    rm -f a.out main main.c main.i main.s main.o a-main.i a-main.s a-main.o
    DNF_REMOVE "$@"
    LOG_INFO "Finish environment cleanup!"
}

main "$@"

