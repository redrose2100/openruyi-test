#!/usr/bin/bash

# Copyright (c) 2024 Huawei Technologies Co.,Ltd.ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.

# #############################################
# @Author    :   yangyuangan
# @Contact   :   yangyuangan@uniontech.com
# @Date      :   2026.04.21
# @License   :   Mulan PSL v2
# @Desc      :   taskset formatting test
# ############################################

source "${OET_PATH}"/libs/locallibs/common_lib.sh

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    DNF_INSTALL "procps"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."
    if ! taskset -c 0,2 true 2>/dev/null; then
        LOG_INFO "CPU 0,2 is not available in this environment: $(taskset -pc $$ 2>&1)"
        exit 255
    fi
    # Use a long-lived process: ping -c 3 can exit before taskset -cp runs.
    taskset -c 0,2 sleep 60 &
    ping_pid=$!
    CHECK_RESULT $? 0 0 "taskset error"
    sleep 1
    taskset -cp "$ping_pid" | grep "current affinity list: 0,2"
    CHECK_RESULT $? 0 0 "taskset error"
    kill "$ping_pid" 2>/dev/null || true
    wait "$ping_pid" 2>/dev/null || true
    taskset 0x1 true
    CHECK_RESULT $? 0 0 "CPU mask 0x1 failed"
    taskset -c 0 true
    CHECK_RESULT $? 0 0 "Bind to CPU 0 failed"
    taskset -c 0 sleep 60 &
    test_pid=$!
    sleep 1
    taskset -a -cp 0 "$test_pid" &> /dev/null
    CHECK_RESULT $? 0 0 "taskset -a parameter failed"
    kill "$test_pid" 2>/dev/null || true
    wait "$test_pid" 2>/dev/null || true
    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf nohup.out
    LOG_INFO "End to restore the test environment."
}

main "$@"

