#!/usr/bin/bash

# Copyright (c) 2020 Huawei Technologies Co.,Ltd.ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.

# #############################################
# @Author    :   duanxuemin
# @Contact   :   duanxuemin_job@163.com
# @Date      :   2020-04-09
# @License   :   Mulan PSL v2
# @Desc      :   fio command test
# ############################################

# shellcheck disable=SC1091,SC2154,SC2034
source ./common/disk_lib.sh
function pre_test() {
    LOG_INFO "Start to prepare the test environment!"
    EXECUTE_T="60m"
    check_free_disk
    DNF_INSTALL fio
    echo "dsafdsfdddddddddddddddddddddddddddddddddddddddddd" >test.txt
    LOG_INFO "End to prepare the test environment!"
}

function run_test() {
    LOG_INFO "Start executing testcase!"
    # fio-genzipf 默认文件大小 500 GiB，不带 -g 时每条命令要算十几分钟；
    # 227 里 -t/-i 各卡 12 分钟以上，最后整例超时。每条都显式限定为 2 GiB。
    fio-genzipf -t normal -g 2 | grep "Generating Normal distribution"
    CHECK_RESULT $? 0 0 "fio-genzipf -t option failed"
    fio-genzipf -i zipf theta -g 2 | grep "Generating Zipf distribution"
    CHECK_RESULT $? 0 0 "Generating Zipf distribution option failed"
    fio-genzipf -i zipf theta -g 2 -o 2 | grep "block_size"
    CHECK_RESULT $? 0 0 "fio-genzipf -i zipf theta -o option failed"
    fio-genzipf -i zipf theta -g 2 -o 2 -c
    CHECK_RESULT $? 0 0 "fio-genzipf -i zipf theta -o 2 -c failed "
    fio-genzipf -g 2 | grep "2 GiB size and 4096 block_size"
    CHECK_RESULT $? 0 0 "fio-genzipf -g option failed"
    # -p 输出的是逐块百分比表（形如 "236, 6"），并没有 "Total" 行；旧断言
    # grep Total 必失败。取第一行校验格式后立即关闭管道，避免整张表写进日志。
    timeout 120 fio-genzipf -p 2 -g 2 2>&1 | head -n 1 | grep -Eq '^[0-9]+, [0-9]+$'
    CHECK_RESULT $? 0 0 "fio-genzipf -p option failed"
    fio-genzipf -b 40000 -g 2 | grep "Generating Zipf distribution"
    CHECK_RESULT $? 0 0 "fio-genzipf -b option failed"
    fio-verify-state test.txt | grep "Version"
    CHECK_RESULT $? 0 0 " fio-verify-state option failed"
    fio-dedupe -t 3 /dev/"${local_disk}" | grep "Will check </dev/${local_disk}>"
    CHECK_RESULT $? 0 0 "fio-dedupe option failed"
    fio-dedupe -d 3 /dev/"${local_disk}" | grep "Will check </dev/${local_disk}>"
    CHECK_RESULT $? 0 0 "fio-dedupe option failed"
    LOG_INFO "End of testcase execution!"
}

function post_test() {
    LOG_INFO "Start environment cleanup."
    rm -rf test.txt 
    DNF_REMOVE
    LOG_INFO "Finish environment cleanup."
}

main "$@"
