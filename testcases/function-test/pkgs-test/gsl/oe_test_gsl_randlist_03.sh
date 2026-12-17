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
    gsl_assert "Failed option: hypergeometric " 0 10 hypergeometric 6 3 5
    gsl_assert "Failed option: laplace " 0 10 laplace 1
    gsl_assert "Failed option: landau " 1 10 landau
    gsl_assert "Failed option: levy " 1 10 levy 1 2
    gsl_assert "Failed option: levy-skew " 1 10 levy-skew 1 2 3
    gsl_assert "Failed option: logarithmic " 1 10 logarithmic 3
    gsl_assert "Failed option: logistic " 1 10 logistic 1
    gsl_assert "Failed option: lognormal " 1 10 lognormal 1 2
    gsl_assert "Failed option: negative-binomial " -1 5 negative-binomial -5 -1
    gsl_assert "Failed option: pareto " 0 5 pareto -5 -1
    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    DNF_REMOVE
    LOG_INFO "End to restore the test environment."
}

main "$@"
