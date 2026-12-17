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
    LOG_INFO "[case-timing] start $(date +%s) $(date +%FT%T)"
    trap 'LOG_INFO "[case-timing] end $(date +%s) $(date +%FT%T) exit=$?"' EXIT
    LOG_INFO "Start to run test."
    echo "Hello, world!" >word
    openssl genrsa -out rsakey.pem -passout pass:123123 2048
    CHECK_RESULT $? 0 0 "openssl genrsa could not create rsakey.pem"
    grep 'PRIVATE KEY' rsakey.pem
    CHECK_RESULT $? 0 0 "rsakey.pem does not contain a PRIVATE KEY block"
    touch rsakey1-pub.pem
    CHECK_RESULT $? 0 0 "could not create the empty rsakey1-pub.pem"
    rm -f wordencp1
    encrypt_out=$(openssl rsautl -encrypt -pubin -inkey rsakey1-pub.pem -in word -out wordencp1 2>&1); enc_rc=$?
    LOG_INFO "openssl rsautl -encrypt with the empty public key exited ${enc_rc}: $(printf '%s' "${encrypt_out}" | tail -2 | tr '\n' ';')"
    CHECK_RESULT "${enc_rc}" 0 1 "the empty public key was accepted for encryption"
    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -f word rsakey.pem rsakey1-pub.pem
    DNF_REMOVE
    LOG_INFO "End to restore the test environment."
}

main "$@"
