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
# @Date      :   2021-01-10
# @License   :   Mulan PSL v2
# @Desc      :   haproxy test
# ############################################

source "$OET_PATH/libs/locallibs/common_lib.sh"
conf="/etc/httpd/conf/httpd.conf"
se_stat="Enforcing"

function pre_test() {
    LOG_INFO "Start environment preparation."
    DNF_INSTALL "httpd curl haproxy hostname selinux-tools"
    se_stat=$(getenforce)
    getenforce | grep Enforcing && setenforce 0

    systemctl stop haproxy
    cp $conf httpd.conf
    sed -i 's/Listen 80/Listen 5001/' $conf
    systemctl restart httpd
    LOG_INFO "End of environmental preparation!"
}

function run_test() {
    LOG_INFO "Start testing..."
    curl -o index.html "$(hostname)" && return 1
    systemctl restart haproxy
    CHECK_RESULT $?
    # 首页文案随发行版不同（openRuyi 不带 openEuler 字样），改为断言
    # haproxy 代理链路的实际结果：HTTP 200 且落盘了页面。
    index_code=$(curl -s -o index.html -w '%{http_code}' "http://$(hostname)/")
    [ "${index_code}" = "200" ] && [ -s index.html ]
    CHECK_RESULT $? 0 0 "haproxy did not serve an HTTP 200 page for $(hostname) (http_code=${index_code})"
    LOG_INFO "Finish test!"
}

function post_test() {
    LOG_INFO "start environment cleanup."
    systemctl stop haproxy
    systemctl stop httpd
    mv -f httpd.conf $conf
    setenforce "$se_stat"
    rm -rf index.html
    DNF_REMOVE "$@"
    LOG_INFO "Finish environment cleanup!"
}

main "$@"
