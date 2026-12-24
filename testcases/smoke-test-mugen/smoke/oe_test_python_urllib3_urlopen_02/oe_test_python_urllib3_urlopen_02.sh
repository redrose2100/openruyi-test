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
# @Author    :   liujingjing
# @Contact   :   liujingjing25812@163.com
# @Date      :   2022/07/18
# @License   :   Mulan PSL v2
# @Desc      :   Test response.getcode
# ############################################

source "${OET_PATH}"/libs/locallibs/common_lib.sh

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    DNF_INSTALL python3-pip
    pip3 install fake_useragent
    # 请求目标改成本地 http 服务：用例要验证的是 urllib 的 urlopen 行为，不是公网站点是否可达。
    web_dir=/tmp/urllib3_urlopen_www
    mkdir -p "${web_dir}"
    echo "openRuyi local fixture" > "${web_dir}/index.html"
    web_port=""
    for p in 8000 8001 8002 8003 8004 8005; do
        if ! (exec 3<>"/dev/tcp/127.0.0.1/${p}") 2>/dev/null; then
            web_port=${p}
            break
        fi
    done
    [ -n "${web_port}" ]
    CHECK_RESULT $? 0 0 "no free local http port in 8000-8005"
    (cd "${web_dir}" && exec python3 -m http.server "${web_port}" >/tmp/urllib3_urlopen_http.log 2>&1) &
    web_pid=$!
    SLEEP_WAIT 2
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."
    expect <<EOF
        log_file testlog
        spawn python3
        expect ">>>" {send "import urllib\r"}
        expect ">>>" {send "import urllib.request\r"}
        expect ">>>" {send "import fake_useragent\r"}
        expect ">>>" {send "from fake_useragent import UserAgent\r"}
        expect ">>>" {send "ua = UserAgent()\r"}
        expect ">>>" {send "headers = {'User-Agent': ua.random}\r"}
        expect ">>>" {send "url = 'http://127.0.0.1:${web_port}/index.html'\r"}
        expect ">>>" {send "request = urllib.request.Request(url=url, headers=headers)\r"}
        expect ">>>" {send "response = urllib.request.urlopen(request)\r"}
        expect ">>>" {send "response.read().decode('utf-8')\r"}
        expect ">>>" {send "response.getcode()\r"}
        expect ">>>" {send "exit()\r"}
        expect eof
EOF
    # 目标页是本地 fixture，"data|body|html" 是当年 baidu 首页才有的字段；
    # 直接校验 fixture 的正文回显。
    grep -q "openRuyi local fixture" testlog
    CHECK_RESULT $? 0 0 "Data return failed (the response body was not returned)"
    # expect 的 testlog 里结果行跟着 send 行回显，取 getcode 后面几行里的 200；
    # 不再依赖 baidu 页面上才有的字段。
    grep -A 3 "getcode" testlog | grep -w 200
    CHECK_RESULT $? 0 0 "Status code return failed"
    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf testlog
    [ -n "${web_pid}" ] && kill "${web_pid}" 2>/dev/null
    rm -rf /tmp/urllib3_urlopen_www /tmp/urllib3_urlopen_http.log
    pip3 uninstall fake_useragent -y
    DNF_REMOVE "$@"
    LOG_INFO "End to restore the test environment."
}

main "$@"
