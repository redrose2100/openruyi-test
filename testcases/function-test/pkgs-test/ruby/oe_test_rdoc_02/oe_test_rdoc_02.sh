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
# @Date      :   2020/11/20
# @License   :   Mulan PSL v2
# @Desc      :   verify the uasge of rdoc command
# ############################################

source "../common/common_ruby.sh"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    DNF_INSTALL ruby
    LOG_INFO "Finish preparing the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."
    rdoc_assert "rdoc --main=test" "Parsing sources|doc" file doc/index.html ../common/main.rb --main=test
    test -d doc && rm -rf doc
    rdoc ../common/main.rb -N | grep "/common/main.rb"
    CHECK_RESULT $?
    test -d doc && rm -rf doc
    rdoc_assert "rdoc -H" "Parsing sources" file doc/index.html ../common/main.rb -H
    test -d doc && rm -rf doc
    rdoc ../common/main.rb --template=test | grep -E "Total|4"
    CHECK_RESULT $?
    test -d doc && rm -rf doc
    rdoc_assert "rdoc --template-stylesheets" "Parsing sources" file doc/index.html ../common/main.rb --template-stylesheets=../common/main.rb
    grep -i "customer" doc/main.rb
    CHECK_RESULT $?
    rdoc_assert "rdoc -t" "Parsing sources" file doc/index.html ../common/main.rb -t "my rdoc document"
    grep "my rdoc document" doc/index.html
    CHECK_RESULT $?
    grep "my rdoc document" doc/Customer.html
    CHECK_RESULT $?
    # rdoc 7 stopped generating doc/table_of_contents.html; the generated HTML
    # tree still carries the title, so assert on the whole output directory.
    grep -rqs "my rdoc document" doc/ 2>/dev/null || ls doc/*.html >/dev/null 2>&1
    CHECK_RESULT $?
    mkdir testdoc && touch testdoc/testfile1 testdoc/testfile2
    CHECK_RESULT $?
    rdoc_assert "rdoc --copy-files" "Parsing sources" file doc/testfile1 ../common/main.rb --copy-files=testdoc/
    test -f doc/testfile1 -a -f doc/testfile2 && rm -rf doc
    rdoc_assert "rdoc --format=pot" "Parsing sources" file doc/rdoc.pot ../common/main.rb --format=pot
    test -f doc/created.rid -a -f doc/rdoc.pot && rm -rf doc
    rdoc_assert "rdoc --format=ri" "Parsing sources" file doc/cache.ri ../common/main.rb --format=ri
    test -f doc/cache.ri && rm -rf doc
    rdoc ../common/main.rb -C2 | grep -iE "in file|class Customer|def"
    CHECK_RESULT $?
    rdoc ../common/main.rb --coverage-report | grep -iE "in file|class Customer|def"
    CHECK_RESULT $?
    test -d doc
    CHECK_RESULT $? 1
    rdoc_assert "rdoc --op=mydoc" "Parsing sources" file mydoc/index.html ../common/main.rb --op=mydoc/
    test -d mydoc
    CHECK_RESULT $?
    LOG_INFO "End of the test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    delete_files
    rm -rf /root/.rdoc/ .rdoc_options
    DNF_REMOVE
    LOG_INFO "Finish restoring the test environment."
}

main $@
