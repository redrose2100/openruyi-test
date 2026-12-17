#!/usr/bin/bash

# Copyright (c) 2022. Huawei Technologies Co.,Ltd.ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.

# #############################################
# @Author    :   huike
# @Contact   :   754873891@qq.com
# @Date      :   2022/11/20
# @License   :   Mulan PSL v2
# @Desc      :   verify the uasge of perl-libwww-perl command
# ############################################
# shellcheck disable=SC2119
source "${OET_PATH}"/libs/locallibs/common_lib.sh

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    DNF_INSTALL "perl-libwww-perl perl-Try-Tiny"
    LOG_INFO "End to prepare the test environment."
}

# openRuyi 的 perl-libwww-perl 只在 /usr/sbin 下提供 lwp-request，
# 没有随包提供 GET/HEAD/POST 这几个别名命令，这里用本函数补齐等价入口
function GET() { lwp-request "$@"; }
function HEAD() { lwp-request -m HEAD "$@"; }
function POST() { lwp-request -m POST "$@"; }

function run_test() {
    LOG_INFO "[case-timing] start $(date +%s) $(date +%FT%T)"
    trap 'LOG_INFO "[case-timing] end $(date +%s) $(date +%FT%T) exit=$?"' EXIT
    LOG_INFO "Start to run test."
    POST -m GET http://www.baidu.com -u 2>&1 | grep 'GET http://www.baidu.com'
    CHECK_RESULT $? 0 0 "Check POST -u failed"
    POST -m GET http://www.baidu.com -U 2>&1 | grep 'User-Agent'
    CHECK_RESULT $? 0 0 "Check POST -U failed"
    POST -m GET http://www.baidu.com -s 2>&1 | grep '200 OK'
    CHECK_RESULT $? 0 0 "Check POST -s failed"
    POST -m GET http://www.baidu.com -S 2>&1 | grep -B 1 "200 OK" | grep 'http://www.baidu.com'
    CHECK_RESULT $? 0 0 "Check POST -S failed"
    POST -m GET http://www.baidu.com -e 2>&1 | grep "Content-Type"
    CHECK_RESULT $? 0 0 "Check POST -e failed"
    POST -m GET http://www.baidu.com -d
    CHECK_RESULT $? 0 0 "Check POST -d failed"
    POST -v 2>&1 | grep 'This is lwp-request version '
    CHECK_RESULT $? 0 0 "Check POST -v failed"
    POST -h 2>&1 | grep -E 'Usage: (lwp-request|POST)'
    CHECK_RESULT $? 0 0 "Check POST -h failed"
    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    DNF_REMOVE
    LOG_INFO "Finish restore the test environment."
}

main "$@"
