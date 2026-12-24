#!/usr/bin/bash

# Copyright (c) 2022. Huawei Technologies Co.,Ltd.ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.

# #############################################
# @Author    :   liujingjing
# @Contact   :   liujingjing25812@163.com
# @Date      :   2022/06/17
# @License   :   Mulan PSL v2
# @Desc      :   Test the basic functions of systemd
# ############################################

source ${OET_PATH}/libs/locallibs/common_lib.sh

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    # Requires= 只表达“B 必须在”，restart 由 B 传播到 A 靠的是 PartOf=；
    # After= 让 A 的启动排在 B 之后，这样 restart 传播时两者时间戳可比。
    echo "[Unit]
Description=Test Service A
Requires=TestB.service
PartOf=TestB.service
After=TestB.service
[Service]
ExecStart=/usr/bin/sleep 200" >/usr/lib/systemd/system/TestA.service
    echo "[Unit]
Description=Test Service B
[Service]
ExecStart=/usr/bin/sleep 200" >/usr/lib/systemd/system/TestB.service
    systemctl daemon-reload
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."
    systemctl start TestA
    CHECK_RESULT $? 0 0 "TestA.service start failed"
    systemctl status TestA | grep running
    CHECK_RESULT $? 0 0 "TestA.service is not running"
    systemctl start TestB
    CHECK_RESULT $? 0 0 "TestB.service start failed"
    systemctl status TestB | grep running
    CHECK_RESULT $? 0 0 "TestB.service is not running"
    systemctl restart TestB
    CHECK_RESULT $? 0 0 "TestB.service restart failed"
    # 比较内核 monotonic 启动时间戳，不再解析本地化的 `systemctl status` 文本；
    # PartOf 的传播是异步的，这里轮询等待 A 追上 B。
    TestB_start=0
    TestA_start=0
    for _ in $(seq 1 20); do
        TestB_start=$(systemctl show TestB -p ActiveEnterTimestampMonotonic --value)
        TestA_start=$(systemctl show TestA -p ActiveEnterTimestampMonotonic --value)
        [ -n "${TestA_start}" ] && [ -n "${TestB_start}" ] && [ "${TestA_start}" -ge "${TestB_start}" ] && break
        sleep 0.5
    done
    [ -n "${TestA_start}" ] && [ -n "${TestB_start}" ] && [ "${TestA_start}" -ge "${TestB_start}" ]
    CHECK_RESULT $? 0 0 "TestA.service restart failed (A start=${TestA_start}, B start=${TestB_start})"
    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    systemctl stop TestA
    systemctl stop TestB
    rm -rf /usr/lib/systemd/system/TestA.service /usr/lib/systemd/system/TestB.service
    LOG_INFO "End to restore the test environment."
}

main "$@"
