#!/usr/bin/bash

# Copyright (c) 2022. Huawei Technologies Co.,Ltd.ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.

###################################
#@Author    :   guheping
#@Contact   :   867559702@qq.com
#@Date      :   2022/9/15
#@License   :   Mulan PSL v2
#@Desc      :   Test "speech-dispatcher" command
###################################

source "${OET_PATH}"/libs/locallibs/common_lib.sh
source "./common_speechd.sh"

function pre_test() {
    LOG_INFO "Start to prepare the test environment"
    DNF_INSTALL "speech-dispatcher"
    LOG_INFO "End to prepare the test environment"
}

function run_test() {
    LOG_INFO "Start to run testcase:oe_test_pyjunitxml."
    ### -h ###
    speech-dispatcher -h | grep "Usage: speech-dispatcher"
    CHECK_RESULT $? 0 0 "L$LINENO: -h No Pass"
    ### -v ###
    speech-dispatcher -v | grep "speech-dispatcher"
    CHECK_RESULT $? 0 0 "L$LINENO: -v No Pass"
    ### -d ###
    speechd_assert "L$LINENO: -d No Pass" speech-dispatcher -d
    ### -s ###
    speechd_assert "L$LINENO: -s No Pass" speech-dispatcher -s
    ### -a ###
    speechd_assert "L$LINENO: -a No Pass" speech-dispatcher -a
    ### -l ###
    speechd_assert "L$LINENO: -l No Pass" speech-dispatcher -l 1
    ### -L ###
    speechd_assert "L$LINENO: -L No Pass" speech-dispatcher -L ./
    ### -c ###
    speechd_assert "L$LINENO: -c No Pass" speech-dispatcher -c unix_socket
    ### -S ###
    speechd_assert "L$LINENO: -S No Pass" speech-dispatcher -S default
    ### -p ###
    speechd_assert "L$LINENO: -p No Pass" speech-dispatcher -p 789
    LOG_INFO "End to run test."
}
function post_test() {
    LOG_INFO "Start to restore the test environment."
    DNF_REMOVE "$@"
    LOG_INFO "End to restore the test environment."
}

main "$@"
