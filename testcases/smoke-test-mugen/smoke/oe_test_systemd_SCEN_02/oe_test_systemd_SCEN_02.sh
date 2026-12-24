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
    # TestB 故意会启动失败，所以不能加 After=（那样 TestA 也会被跳过）；
    # 只加 PartOf=，它才是“B restart 传播到 A”的依赖。
    echo "[Unit]
Description=Test Service A
Requires=TestB.service
PartOf=TestB.service
[Service]
ExecStart=/usr/bin/sleep 200" >/usr/lib/systemd/system/TestA.service
    echo "[Unit]
Description=Test Service B
[Service]
ExecStart=/usr/bin/slee 200" >/usr/lib/systemd/system/TestB.service
    systemctl daemon-reload
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."
    systemctl start TestB
    CHECK_RESULT $? 0 0 "TestB.service start success"
    for i in $(seq 1 20); do
        systemctl is-failed TestB && break
        sleep 0.5
    done
    systemctl status TestB | grep failed
    CHECK_RESULT $? 0 0 "TestB.service is not failed"
    systemctl start TestA
    CHECK_RESULT $? 0 0 "TestA.service start failed"
    systemctl status TestA | grep running
    CHECK_RESULT $? 0 0 "TestA.service is not running"
    TestA_start_before=$(systemctl show TestA -p ActiveEnterTimestampMonotonic --value)
    systemctl restart TestB
    CHECK_RESULT $? 0 0 "TestB.service restart failed"
    # systemctl restart 返回时 TestB 还没进入 failed，先等它真的 failed。
    for i in $(seq 1 20); do
        systemctl is-failed TestB && break
        sleep 0.5
    done
    test -n "${TestA_start_before}"
    CHECK_RESULT $? 0 0 "cannot read the start time of TestA.service before the restart"
    # 判据：B restart 后 A 必须被真正重启（单调时钟启动时间前进），
    # 不解析本地化的 status 文本，也不依赖 A/B 两次启动的先后。
    TestA_start=0
    for _ in $(seq 1 20); do
        TestA_start=$(systemctl show TestA -p ActiveEnterTimestampMonotonic --value)
        [ -n "${TestA_start}" ] && [ "${TestA_start}" -gt "${TestA_start_before}" ] && break
        sleep 0.5
    done
    systemctl is-active --quiet TestA && [ -n "${TestA_start}" ] && [ "${TestA_start}" -gt "${TestA_start_before}" ]
    CHECK_RESULT $? 0 0 "TestA.service restart failed (A start before=${TestA_start_before}, after=${TestA_start})"
    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    sed -i "s/slee/sleep/g" /usr/lib/systemd/system/TestB.service
    systemctl daemon-reload
    systemctl restart TestB
    systemctl stop TestA
    systemctl stop TestB
    rm -rf /usr/lib/systemd/system/TestA.service /usr/lib/systemd/system/TestB.service
    LOG_INFO "End to restore the test environment."
}

main "$@"
