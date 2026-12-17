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
#@Desc          :   Exception scenarios: the key is empty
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
    openssl rsa -in rsakey.pem -pubout -out rsakey-pub.pem
    CHECK_RESULT $? 0 0 "openssl rsa -pubout could not derive rsakey-pub.pem"
    grep 'BEGIN PUBLIC KEY' rsakey-pub.pem
    CHECK_RESULT $? 0 0 "rsakey-pub.pem does not contain a BEGIN PUBLIC KEY block"
    openssl rsautl -encrypt -pubin -inkey rsakey-pub.pem -in word -out wordencp1
    CHECK_RESULT $? 0 0 "openssl rsautl -encrypt with the generated public key failed"
    true >rsakey.pem
    rm -f word_replain1
    decrypt_out=$(openssl rsautl -decrypt -inkey rsakey.pem -in wordencp1 -out word_replain1 2>&1); dec2_rc=$?
    LOG_INFO "openssl rsautl -decrypt with the empty private key exited ${dec2_rc}: $(printf '%s' "${decrypt_out}" | tail -2 | tr '\n' ';')"
    CHECK_RESULT "${dec2_rc}" 0 1 "the empty private key was accepted for decryption"
    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -f word rsakey.pem rsakey-pub.pem wordencp1
    DNF_REMOVE
    LOG_INFO "End to restore the test environment."
}

main "$@"
