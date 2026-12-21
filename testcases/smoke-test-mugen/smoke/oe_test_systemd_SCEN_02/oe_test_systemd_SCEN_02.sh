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
    echo "[Unit]
Description=Test Service A
Requires=TestB.service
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
    systemctl restart TestB
    CHECK_RESULT $? 0 0 "TestB.service restart failed"
    # systemctl restart 返回时 TestB 还没进入 failed，此刻 status 里没有 failed 行，
    # $TestB_status 为空，后面的 grep 退化成无参数并返回 2（把"取不到值"伪装成断言红）。
    # 先等 TestB 真的 failed，再取失败时间做比较。
    for i in $(seq 1 20); do
        systemctl is-failed TestB && break
        sleep 0.5
    done
    TestB_status=$(systemctl status TestB | grep failed | awk '{print $8}')
    test -n "${TestB_status}"
    CHECK_RESULT $? 0 0 "cannot read the failure time of TestB.service"
    systemctl status TestA | grep running | grep -F -- "${TestB_status}"
    CHECK_RESULT $? 0 0 "TestA.service restart failed"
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
