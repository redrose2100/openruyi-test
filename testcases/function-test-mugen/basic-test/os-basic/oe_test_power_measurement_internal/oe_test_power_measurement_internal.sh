#!/usr/bin/bash

# Copyright (c) 2021. Huawei Technologies Co.,Ltd.ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.

# #############################################
# @Author    :   Classicriver_jia
# @Contact   :   classicriver_jia@foxmail.com
# @Date      :   2020-4-9
# @License   :   Mulan PSL v2
# @Desc      :   Set the measurement interval
# #############################################
# shellcheck disable=SC2119
source "${OET_PATH}/libs/locallibs/common_lib.sh"

# powertop measures for 5s plus startup; mugen.sh reads this upper bound.
# shellcheck disable=SC2034
EXECUTE_T=180

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    DNF_INSTALL powertop
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."
    # powertop 2.16 needs a terminal for the interactive UI ("Error opening
    # terminal: unknown." under nohup) and its text output says "wakeup/s" /
    # "Wakeups/s", not "wakeups/second". --csv is the non-tty mode.
    powertop --csv=powertop.csv --time=5 >powertop.out 2>&1
    CHECK_RESULT $? 0 0 "powertop --csv --time=5 failed"
    cat powertop.out powertop.csv
    test -s powertop.csv
    CHECK_RESULT $? 0 0 "powertop csv is empty"
    grep -q "Wakeups/s" powertop.csv
    CHECK_RESULT $? 0 0 "no Wakeups/s column in powertop csv"
    grep -Eq "^System: ,[0-9.]+  wakeup/s" powertop.csv
    CHECK_RESULT $? 0 0 "no numeric system wakeup rate in powertop csv"
    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf nohup.out powertop.csv powertop.out
    DNF_REMOVE
    LOG_INFO "End to restore the test environment."
}

main "$@"
