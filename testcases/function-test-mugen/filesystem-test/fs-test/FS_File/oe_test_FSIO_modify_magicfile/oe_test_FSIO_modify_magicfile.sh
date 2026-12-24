#!/usr/bin/bash

# Copyright (c) 2022 Huawei Technologies Co.,Ltd.ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.
####################################
#@Author    	:   @meitingli
#@Contact   	:   bubble_mt@outlook.com
#@Date      	:   2020-12-02
#@License   	:   Mulan PSL v2
#@Desc      	:   Take the test bzip2
#####################################

source ${OET_PATH}/libs/locallibs/common_lib.sh

function pre_test() {
    LOG_INFO "Start environment preparation."
    # /etc/magic 在基础镜像里可能不存在，存在时才备份，避免 mv 失败后
    # post_test 又用不存在的 .bak 覆盖真实的 /etc/magic。
    if [ -f /etc/magic ]; then
        mv /etc/magic /etc/magic.bak
    fi
    cp ./magicfile /etc/magic
    LOG_INFO "End of environmental preparation!"
}

function run_test() {
    LOG_INFO "Start to run test."
    # file 5.x 的默认 magic 搜索路径不保证包含 /etc/magic（基础镜像里通常只有
    # 编译好的 /usr/share/misc/magic.mgc），显式 -m 才能确保被测的是本用例写入的
    # magic 文件；否则 file 仍报 "C source, ASCII text"。
    file -m /etc/magic ./testFile.c | grep "TESTC, ASCII text"
    CHECK_RESULT $? 0 0 "The modified magic file doesn't work."
    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -f /etc/magic
    if [ -f /etc/magic.bak ]; then
        mv /etc/magic.bak /etc/magic
    fi
    LOG_INFO "End to restore the test environment."
}

main $@
