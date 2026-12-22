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
# @Date      :   2022/06/24
# @License   :   Mulan PSL v2
# @Desc      :   Test the basic functions of pip3
# ############################################
# shellcheck disable=SC2119
source "${OET_PATH}"/libs/locallibs/common_lib.sh

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    DNF_INSTALL python3-pip
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."
    # openRuyi 用 rpm 提供 python3-requests/urllib3/charset-normalizer，
    # pip 既不能卸载它们（没有 RECORD），也不该覆盖它们的文件。
    # 因此所有安装都加 --ignore-installed，并用临时 PYTHONUSERBASE 隔离
    # --user 站点：断言/列举只看这个空站点，不依赖系统里装了什么。
    export PYTHONUSERBASE="/tmp/pip_user_base_$$"
    pip3 install --user --ignore-installed requests
    CHECK_RESULT $? 0 0 "Failed to execute pip3 install --user"
    SLEEP_WAIT 3
    test -d "${PYTHONUSERBASE}"/lib/python*/site-packages/requests
    CHECK_RESULT $? 0 0 "Failed to find site-packages/requests in ${PYTHONUSERBASE}"
    pip3 uninstall requests -y
    pip3 install --root /tmp --ignore-installed requests
    CHECK_RESULT $? 0 0 "Failed to execute pip3 install --root"
    test -d /tmp/usr/local/lib/python*/site-packages/requests
    CHECK_RESULT $? 0 0 "Failed to find site-packages/requests in /tmp"
    rm -rf /tmp/usr
    pip3 install --prefix /tmp --ignore-installed requests
    CHECK_RESULT $? 0 0 "Failed to execute pip3 install --prefix"
    test -d /tmp/lib/python*/site-packages/requests
    CHECK_RESULT $? 0 0 "Failed to find requests in /tmp"
    pip3 list --user | grep "charset-normalizer"
    CHECK_RESULT $? 0 0 "Failed to execute pip3 list --user"
    # requests 已在上面从 user 站点卸载；这里只卸 charset-normalizer，
    # 避免 pip 在处理已无 user 副本的 requests 时因 rpm 包无 RECORD 而中断。
    pip3 uninstall -y charset-normalizer
    pip3 install --user --ignore-installed --no-deps requests
    CHECK_RESULT $? 0 0 "Failed to execute pip3 install --no-deps"
    pip3 list --user | grep "charset-normalizer"
    CHECK_RESULT $? 0 1 "Succeed to execute pip3 list --user"
    pip3 install --user --ignore-installed --force-reinstall requests | grep Successfully
    CHECK_RESULT $? 0 0 "Failed to execute pip3 install --force-reinstall"
    pip3 install --user --upgrade requests | grep already
    CHECK_RESULT $? 0 0 "Failed to execute pip3 install --upgrade"
    pip3 uninstall -y requests
    pip3 install --user --ignore-installed --upgrade requests | grep Successfully
    CHECK_RESULT $? 0 0 "Failed to repead execute pip3 install --upgrade"
    pip3 install --user --ignore-installed requests | grep -C 2 "Installing collected packages" | grep "Successfully installed" | grep requests
    CHECK_RESULT $? 0 0 "Failed to execute pip3 install --ignore-installed"
    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf /tmp/lib /tmp/local
    # 只删本轮创建的临时 user 站点，rpm 提供的系统包一个也不动。
    [ -n "${PYTHONUSERBASE}" ] && rm -rf "${PYTHONUSERBASE}"
    DNF_REMOVE
    LOG_INFO "End to restore the test environment."
}

main "$@"
