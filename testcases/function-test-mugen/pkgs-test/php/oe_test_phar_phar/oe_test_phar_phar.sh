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
# @Author    :   liujuan
# @Contact   :   lchutian@163.com
# @Date      :   2020/10/19
# @License   :   Mulan PSL v2
# @Desc      :   verify the uasge of phar.phar command
# ############################################

source "$OET_PATH/libs/locallibs/common_lib.sh"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    DNF_INSTALL php
    # php 8.5 quotes the path in `php --ini`; strip quotes before test -f
    PHP_INI=$(php --ini 2>/dev/null | awk -F': *' '/Loaded Configuration File/{print $2}' | tr -d '"')
    if [ -z "${PHP_INI}" ] || [ "${PHP_INI}" = "(none)" ]; then
        PHP_INI=/etc/php/php.ini
    fi
    test -f "${PHP_INI}" || { LOG_ERROR "php.ini not found: ${PHP_INI}"; exit 1; }
    sed -i 's/^[;[:space:]]*phar\.readonly[[:space:]]*=.*/phar.readonly = Off/' "${PHP_INI}" || exit 1
    LOG_INFO "Finish preparing the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."
    php ../common/testBuild.php
    CHECK_RESULT $? 0 0 "php ../common/testBuild.php failed: rc=$?"
    test -f test.phar
    CHECK_RESULT $? 0 0 "expected test.phar to exist: $(ls -ld test.phar 2>&1 | head -1)"
    phar.phar help | grep "/usr/bin/phar.phar <command> \[options\]"
    CHECK_RESULT $? 0 0 "phar.phar help | grep \"/usr/bin/phar.phar <command> \[options\]\" failed: rc=$?"
    phar.phar help-list | grep "add compress delete extract help help-list info list meta-del meta-get meta-set pack sign stub-get stub-set tree version"
    CHECK_RESULT $? 0 0 "phar.phar help-list | grep \"add compress delete extract help help-list info list meta-del meta-get meta-set pack sign stub-get stub-set tree version\" failed: rc=$?"
    phar.phar version | grep -i "version"
    CHECK_RESULT $? 0 0 "phar.phar version | grep -i \"version\" failed: rc=$?"

    phar.phar add -f test.phar ../common/project/ | grep -E "lib/lib_a.php|template/msg.html|Lib.php|file/test.css|file/test.js|index.php"
    CHECK_RESULT $? 0 0 "phar.phar add -f test.phar ../common/project/ | grep -E \"lib/lib_a.php|template/msg.html|Lib.php|file/test.css|file/test.js|index.php\" failed: rc=$?"
    phar.phar add -f test.phar -a tt.phar ../common/project/
    CHECK_RESULT $? 0 0 "phar.phar add -f test.phar -a tt.phar ../common/project/ failed: rc=$?"
    phar.phar info -f test.phar | grep "Uncompressed-files: 6"
    CHECK_RESULT $? 0 0 "phar.phar info -f test.phar | grep \"Uncompressed-files: 6\" failed: rc=$?"
    phar.phar add -f test.phar -c gz ../common/project/
    CHECK_RESULT $? 0 0 "phar.phar add -f test.phar -c gz ../common/project/ failed: rc=$?"
    phar.phar info -f test.phar | grep 'Compressed-gz.*6'
    CHECK_RESULT $? 0 0 "phar.phar info -f test.phar | grep 'Compressed-gz.*6' failed: rc=$?"
    phar.phar add -f test.phar -i .php ../common/project/ | grep ".php"
    CHECK_RESULT $? 0 0 "phar.phar add -f test.phar -i .php ../common/project/ | grep \".php\" failed: rc=$?"
    phar.phar add -f test.phar -l 1 ../common/project/ | grep -E "lib_a.php|msg.html|Lib.php|test.css|test.js|index.php"
    CHECK_RESULT $? 0 0 "phar.phar add -f test.phar -l 1 ../common/project/ | grep -E \"lib_a.php|msg.html|Lib.php|test.css|test.js|index.php\" failed: rc=$?"
    phar.phar add -f test.phar -x .php ../common/project/ | grep ".php"
    CHECK_RESULT $? 1 0 "phar.phar add -f test.phar -x .php ../common/project/ | grep \".php\" should exit non-zero, expected rc=1, actual rc=$?"

    phar.phar info -f test.phar | grep "Uncompressed-files: 10"
    CHECK_RESULT $? 0 0 "phar.phar info -f test.phar | grep \"Uncompressed-files: 10\" failed: rc=$?"
    phar.phar compress -f test.phar -c bz2
    CHECK_RESULT $? 0 0 "phar.phar compress -f test.phar -c bz2 failed: rc=$?"
    phar.phar info -f test.phar | grep "Compressed-bz2.*10"
    CHECK_RESULT $? 0 0 "phar.phar info -f test.phar | grep \"Compressed-bz2.*10\" failed: rc=$?"
    phar.phar compress -f test.phar -c bz2 -e lib/lib_a.php
    CHECK_RESULT $? 0 0 "phar.phar compress -f test.phar -c bz2 -e lib/lib_a.php failed: rc=$?"

    b_count=$(phar.phar list -f test.phar | wc -l)
    phar.phar delete -f test.phar -e lib_a.php
    CHECK_RESULT $? 0 0 "phar.phar delete -f test.phar -e lib_a.php failed: rc=$?"
    a_count=$(phar.phar list -f test.phar | wc -l)
    test $b_count -eq $a_count
    CHECK_RESULT $? 1 0 "the phar file count did not change as expected after delete: b_count=${b_count} a_count=${a_count} (expected rc=1, actual rc=$?)"
    phar.phar list -f test.phar | grep "test.phar/lib_a.php"
    CHECK_RESULT $? 1 0 "phar.phar list -f test.phar | grep \"test.phar/lib_a.php\" should exit non-zero, expected rc=1, actual rc=$?"

    phar.phar extract -f test.phar test1/ | grep "ok"
    CHECK_RESULT $? 0 0 "phar.phar extract -f test.phar test1/ | grep \"ok\" failed: rc=$?"
    test -d test1
    CHECK_RESULT $? 0 0 "expected test1 to exist: $(ls -ld test1 2>&1 | head -1)"
    phar.phar extract -f test.phar -i .css test2/ | grep "ok"
    CHECK_RESULT $? 0 0 "phar.phar extract -f test.phar -i .css test2/ | grep \"ok\" failed: rc=$?"
    test -d test2
    CHECK_RESULT $? 0 0 "expected test2 to exist: $(ls -ld test2 2>&1 | head -1)"
    phar.phar extract -f test.phar -x .css test3/ | grep "ok"
    CHECK_RESULT $? 0 0 "phar.phar extract -f test.phar -x .css test3/ | grep \"ok\" failed: rc=$?"
    test -d test3
    CHECK_RESULT $? 0 0 "expected test3 to exist: $(ls -ld test3 2>&1 | head -1)"

    phar.phar info -f test.phar | grep -E "Alias|Hash-type|Hash|Entries|Uncompressed-files|Compressed-files|Compressed-gz|Compressed-bz2|Uncompressed-size|Compressed-size|Compression-ratio|Metadata-global|Metadata-files|Stub-size"
    CHECK_RESULT $? 0 0 "phar.phar info -f test.phar | grep -E \"Alias|Hash-type|Hash|Entries|Uncompressed-files|Compressed-files|Compressed-gz|Compressed-bz2|Uncompressed-size|Compressed-size|Compression-ratio|Metadata-global|Metadata-files|Stub-size\" failed: rc=$?"
    phar.phar info -f test.phar -k 3
    CHECK_RESULT $? 1 0 "phar.phar info -f test.phar -k 3 should exit non-zero, expected rc=1, actual rc=$?"

    phar.phar list -f test.phar | grep "phar:"
    CHECK_RESULT $? 0 0 "phar.phar list -f test.phar | grep \"phar:\" failed: rc=$?"
    phar.phar list -f test.phar -i lib | grep "lib"
    CHECK_RESULT $? 0 0 "phar.phar list -f test.phar -i lib | grep \"lib\" failed: rc=$?"
    phar.phar list -f test.phar -x .css | grep ".css"
    CHECK_RESULT $? 1 0 "phar.phar list -f test.phar -x .css | grep \".css\" should exit non-zero, expected rc=1, actual rc=$?"

    phar.phar meta-del -f test.phar
    CHECK_RESULT $? 0 0 "phar.phar meta-del -f test.phar failed: rc=$?"
    phar.phar meta-del -f test.phar -k 3
    CHECK_RESULT $? 1 0 "phar.phar meta-del -f test.phar -k 3 should exit non-zero, expected rc=1, actual rc=$?"
    phar.phar meta-del -f test.phar -e /lib/lib_a.php
    CHECK_RESULT $? 0 0 "phar.phar meta-del -f test.phar -e /lib/lib_a.php failed: rc=$?"

    phar.phar meta-get -f test.phar | grep "No Metadata"
    CHECK_RESULT $? 0 0 "phar.phar meta-get -f test.phar | grep \"No Metadata\" failed: rc=$?"
    phar.phar meta-get -f test.phar -k 2 | grep "No Metadata"
    CHECK_RESULT $? 0 0 "phar.phar meta-get -f test.phar -k 2 | grep \"No Metadata\" failed: rc=$?"
    phar.phar meta-get -f test.phar -e /lib/lib_a.php | grep "No Metadata"
    CHECK_RESULT $? 0 0 "phar.phar meta-get -f test.phar -e /lib/lib_a.php | grep \"No Metadata\" failed: rc=$?"

    phar.phar pack -f test.phar test1/
    CHECK_RESULT $? 0 0 "phar.phar pack -f test.phar test1/ failed: rc=$?"
    phar.phar pack -f test.phar -b dd test1/
    CHECK_RESULT $? 0 0 "phar.phar pack -f test.phar -b dd test1/ failed: rc=$?"
    phar.phar info -f test.phar | grep "Uncompressed-files: 9"
    CHECK_RESULT $? 0 0 "phar.phar info -f test.phar | grep \"Uncompressed-files: 9\" failed: rc=$?"
    phar.phar pack -f test.phar -c gz test1/
    CHECK_RESULT $? 0 0 "phar.phar pack -f test.phar -c gz test1/ failed: rc=$?"
    phar.phar info -f test.phar | grep "Compressed-gz.*9"
    CHECK_RESULT $? 0 0 "phar.phar info -f test.phar | grep \"Compressed-gz.*9\" failed: rc=$?"
    phar.phar pack -f test.phar -h md5 test1/
    CHECK_RESULT $? 0 0 "phar.phar pack -f test.phar -h md5 test1/ failed: rc=$?"
    phar.phar info -f test.phar | grep "MD5"
    CHECK_RESULT $? 0 0 "phar.phar info -f test.phar | grep \"MD5\" failed: rc=$?"
    phar.phar pack -f test.phar -i .php test1/ | grep ".php"
    CHECK_RESULT $? 0 0 "phar.phar pack -f test.phar -i .php test1/ | grep \".php\" failed: rc=$?"
    phar.phar pack -f test.phar -l 1 test1/
    CHECK_RESULT $? 0 0 "phar.phar pack -f test.phar -l 1 test1/ failed: rc=$?"
    phar.phar pack -f test.phar -p 0 test1/
    CHECK_RESULT $? 0 0 "phar.phar pack -f test.phar -p 0 test1/ failed: rc=$?"
    phar.phar pack -f test.phar -x .css test1/ | grep ".css"
    CHECK_RESULT $? 1 0 "phar.phar pack -f test.phar -x .css test1/ | grep \".css\" should exit non-zero, expected rc=1, actual rc=$?"

    phar.phar tree -f test.phar | grep -E "file|lib|template"
    CHECK_RESULT $? 0 0 "phar.phar tree -f test.phar | grep -E \"file|lib|template\" failed: rc=$?"
    phar.phar tree -f test.phar -i lib | grep "lib"
    CHECK_RESULT $? 0 0 "phar.phar tree -f test.phar -i lib | grep \"lib\" failed: rc=$?"
    phar.phar tree -f test.phar -x file | grep "file"
    CHECK_RESULT $? 1 0 "phar.phar tree -f test.phar -x file | grep \"file\" should exit non-zero, expected rc=1, actual rc=$?"

    phar.phar sign -f test.phar -h sha512
    CHECK_RESULT $? 0 0 "phar.phar sign -f test.phar -h sha512 failed: rc=$?"
    phar.phar info -f test.phar | grep "SHA-512"
    CHECK_RESULT $? 0 0 "phar.phar info -f test.phar | grep \"SHA-512\" failed: rc=$?"
    openssl genrsa -out ca.key 1024
    CHECK_RESULT $? 0 0 "openssl genrsa -out ca.key 1024 failed: rc=$?"
    test -f ca.key
    CHECK_RESULT $? 0 0 "expected ca.key to exist: $(ls -ld ca.key 2>&1 | head -1)"
    phar.phar sign -f test.phar -h openssl -y ca.key
    CHECK_RESULT $? 0 0 "phar.phar sign -f test.phar -h openssl -y ca.key failed: rc=$?"
    LOG_INFO "End of the test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    test -n "${PHP_INI}" -a -f "${PHP_INI}" && sed -i 's/^[[:space:]]*phar\.readonly[[:space:]]*=.*/;phar.readonly = On/' "${PHP_INI}"
    true
    rm -rf $(ls | grep -v ".sh")
    DNF_REMOVE
    LOG_INFO "Finish restoring the test environment."
}

main $@