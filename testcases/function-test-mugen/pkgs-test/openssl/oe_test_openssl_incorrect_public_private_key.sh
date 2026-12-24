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
#@Desc          :   Exception scenarios: the key is incorrect,the public key is incorrect
#####################################
# shellcheck disable=SC2119

source "${OET_PATH}/libs/locallibs/common_lib.sh"

function pre_test() {
    LOG_INFO "Start environment preparation."
    # 用例用 diff 比对公钥/私钥，diff 来自 diffutils（不装则 rc=127 直接判失败）
    DNF_INSTALL "openssl diffutils"
    LOG_INFO "End of environmental preparation!"
}

function run_test() {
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
    openssl genrsa -out other_rsakey.pem 2048
    CHECK_RESULT $? 0 0 "openssl genrsa could not create other_rsakey.pem (second key pair)"
    openssl rsa -in other_rsakey.pem -pubout -out other_rsakey-pub.pem
    CHECK_RESULT $? 0 0 "openssl rsa -pubout could not derive other_rsakey-pub.pem"
    openssl rsautl -encrypt -pubin -inkey other_rsakey-pub.pem -in word -out wordencp2
    CHECK_RESULT $? 0 0 "encrypting with the other key pair's public key failed"
    openssl rsautl -decrypt -inkey rsakey.pem -in wordencp2 -out word_wrongkey 2>&1
    CHECK_RESULT $? 0 1 "a foreign private key successfully decrypted data encrypted with another public key"
    # 判据是"错密钥解不出原文"：openssl 会先建出 -out 文件再校验填充，
    # 失败时留下一个空/垃圾文件是正常现象，不能拿文件大小当判据。
    if [ -e word_wrongkey ]; then
        ! cmp -s word word_wrongkey
        CHECK_RESULT $? 0 0 "a wrong-key decryption recovered the original plaintext"
    fi
    openssl rsautl -encrypt -pubin -inkey rsakey-pub.pem -in word -out wordencp2
    CHECK_RESULT $? 0 0 "encrypting with the key pair's own public key failed"
    test -f wordencp2
    CHECK_RESULT $? 0 0 "wordencp2 was not created"
    openssl rsautl -decrypt -inkey rsakey.pem -in wordencp2 -out word_replain2
    CHECK_RESULT $? 0 0 "the matching private key failed to decrypt its own public key's data"
    diff word word_replain2
    CHECK_RESULT $? 0 0 "decrypted plaintext differs from the original"
    echo "999" >error_rsakey.pem
    rm -f word_replain2
    dec_out=$(openssl rsautl -decrypt -inkey error_rsakey.pem -in wordencp2 -out word_replain2 2>&1); dec_rc=$?
    LOG_INFO "openssl rsautl -decrypt with an invalid key exited ${dec_rc}: $(printf '%s' "${dec_out}" | tail -2 | tr '\n' ';')"
    CHECK_RESULT "${dec_rc}" 0 1 "an invalid private key was accepted for decryption"
    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    for file in *; do
        if [[ $file != *.sh && $file != common ]]; then
            rm -f "$file"
        fi
    done
    DNF_REMOVE
    LOG_INFO "End to restore the test environment."
}

main "$@"
