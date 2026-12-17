#!/usr/bin/bash

# Copyright (c) 2022. Huawei Technologies Co.,Ltd.ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more detaitest -f.

# #############################################
# @Author    :   huangdaohong
# @Contact   :   3170809690@qq.com
# @Date      :   2022/08/18
# @License   :   Mulan PSL v2
# @Desc      :   Test gsl-randlist
# #############################################

source "../common/common_lib.sh"
source "./common_gsl.sh"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    DNF_INSTALL "gsl"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."
    gsl_assert "Failed option: exponential " 0 10 exponential 1
    gsl_assert "Failed option: exppow " 0 10 exppow 1 2
    gsl_assert "Failed option: fdist " 1 10 fdist 10 1
    gsl_assert "Failed option: flat " 1 10 flat 10 1
    gsl_assert "Failed option: gamma " 1 10 gamma 10 1
    gsl_assert "Failed option: gaussian-tail " 1 10 gaussian-tail 10 1
    gsl_assert "Failed option: gaussian " 1 10 gaussian 10
    gsl_assert "Failed option: geometric " 1 10 geometric 1
    gsl_assert "Failed option: gumbel1 " 1 10 gumbel1 1 2
    gsl_assert "Failed option: gumbel2 " 1 10 gumbel2 1 2
    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    DNF_REMOVE
    LOG_INFO "End to restore the test environment."
}

main "$@"
