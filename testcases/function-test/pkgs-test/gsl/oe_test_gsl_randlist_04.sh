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
    gsl_assert "Failed option: pascal " 2 10 pascal 0.1 6
    gsl_assert "Failed option: poisson " 2 10 poisson 1
    gsl_assert "Failed option: rayleigh-tail " 1 10 rayleigh-tail 1 2
    gsl_assert "Failed option: rayleigh " 1 10 rayleigh 1
    gsl_assert "Failed option: tdist " 1 10 tdist 1
    gsl_assert "Failed option: ugaussian-tail " 1 10 ugaussian-tail 1
    gsl_assert "Failed option: ugaussian " 1 10 ugaussian
    gsl_assert "Failed option: weibull " 1 10 weibull 1 2
    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    DNF_REMOVE
    LOG_INFO "End to restore the test environment."
}

main "$@"
