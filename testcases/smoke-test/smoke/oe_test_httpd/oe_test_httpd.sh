#!/usr/bin/bash

# Copyright (c) 2021 Huawei Technologies Co.,Ltd.ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.

# #############################################
# @Author    :   lutianxiong
# @Contact   :   lutianxiong@huawei.com
# @Date      :   2020-10-10
# @License   :   Mulan PSL v2
# @Desc      :   httpd test
# ############################################

source "$OET_PATH/libs/locallibs/common_lib.sh"

function pre_test() {
    LOG_INFO "Start environment preparation."
    DNF_INSTALL "httpd curl selinux-tools"
    getenforce | grep Enforcing && setenforce 0
    # openRuyi 的 httpd 不提供默认首页，测试页由用例自建（原站页面先备份）。
    if [ -f /var/www/html/index.html ]; then
        cp -f /var/www/html/index.html /var/www/html/index.html.casebak
    fi
    LOG_INFO "End of environmental preparation!"
}

function run_test() {
    LOG_INFO "Start testing..."
    systemctl start httpd
    CHECK_RESULT $? 0 0 "httpd start fail"
    echo "Test Page for openRuyi" >/var/www/html/index.html
    curl -o index.html localhost
    CHECK_RESULT $? 0 0 "curl -o index.html fail"
    grep -q "Test Page" index.html
    CHECK_RESULT $? 0 0 "grep -q 'Test Page' fail"
    systemctl status httpd | grep "active (running)"
    CHECK_RESULT $? 0 0 "httpd status fail"
    httpd -v | grep "Server version"
    CHECK_RESULT $? 0 0 "httpd version fail"
    httpd -t
    CHECK_RESULT $? 0 0 "httpd config syntax fail"
    LOG_INFO "Finish test!"
}

function post_test() {
    LOG_INFO "start environment cleanup."
    systemctl stop httpd
    rm -rf index.html
    if [ -f /var/www/html/index.html.casebak ]; then
        mv -f /var/www/html/index.html.casebak /var/www/html/index.html
    else
        rm -f /var/www/html/index.html
    fi
    DNF_REMOVE "$@"
    getenforce | grep Enforcing || setenforce 1
    LOG_INFO "Finish environment cleanup!"
}

main "$@"
