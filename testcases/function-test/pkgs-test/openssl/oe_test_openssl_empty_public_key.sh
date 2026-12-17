#!/usr/bin/bash

# Copyright (c) 2022. Huawei Technologies Co.,Ltd.ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.
####################################
#@Author        :   zhujinlong
#@Contact       :   zhujinlong@163.com
#@Date          :   2020-07-24
#@License       :   Mulan PSL v2
#@Desc          :   Exception scenarios: the public key is empty
#####################################
# shellcheck disable=SC2119

source "${OET_PATH}/libs/locallibs/common_lib.sh"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    DNF_INSTALL "openssl"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."
    echo "Hello, world!" >word
    openssl genrsa -out rsakey.pem -passout pass:123123 2048
    CHECK_RESULT $? 0 0 "openssl genrsa could not create rsakey.pem"
    grep 'PRIVATE KEY' rsakey.pem
    CHECK_RESULT $? 0 0 "rsakey.pem does not contain a PRIVATE KEY block"
    touch rsakey1-pub.pem
    CHECK_RESULT $? 0 0 "could not create the empty rsakey1-pub.pem"
    encrypt_out=$(openssl rsautl -encrypt -pubin -inkey rsakey1-pub.pem -in word -out wordencp1 2>&1)
    printf '%s\n' "${encrypt_out}" | grep -E "unable to load Public Key|Could not read public key|Could not find private key of public key"
    CHECK_RESULT $? 0 0 "empty public key was rejected without the expected error: openssl rsautl -encrypt -pubin -inkey rsakey1-pub.pem -> $(printf '%s' "${encrypt_out}" | tail -2)"
    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -f word rsakey.pem rsakey1-pub.pem
    DNF_REMOVE
    LOG_INFO "End to restore the test environment."
}

main "$@"
