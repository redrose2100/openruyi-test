#! /usr/bin/bash

# Copyright (c) 2023. Huawei Technologies Co.,Ltd.ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.

# #############################################
# @Author    :   deepin12
# @Contact   :   chenyia@uniontech.com
# @Date      :   2023-08-3
# @License   :   Mulan PSL v2
# @Desc      :   Use fc-cache case
# ############################################

source "${OET_PATH}"/libs/locallibs/common_lib.sh

function pre_test() {
    LOG_INFO "Start environment preparation."
    DNF_INSTALL "fontconfig fonts-dejavu"
    fc-cache -f
    OLD_LANG=$LANG
    export LANG=en_US.UTF-8    
    LOG_INFO "End of environmental preparation!"
}

function run_test() {
    LOG_INFO "Start to run test."
    fc-cache -frv >/dev/null
    CHECK_RESULT $? 0 0 "Build cache failure"
    fc-cache -E -v /usr/share/fonts/truetype >/tmp/fc-cache-e.log 2>&1
    grep -qE "[1-9][0-9]* fonts" /tmp/fc-cache-e.log
    CHECK_RESULT $? 0 0 "There is no font in the directory"
    fc-cache -s /home/
    CHECK_RESULT $? 0 0  "Failed to scan the home directory. Procedure"
    fc-list -V
    CHECK_RESULT $? 0 0  "Description Failed to view the version information"
    fc-list -h
    CHECK_RESULT $? 0 0  "Description Failed to view the help information"
    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to clean the test environment."
    export LANG=${OLD_LANG}
    rm -f /tmp/fc-cache-e.log
    LOG_INFO "End to clean the test environment."
}

main "$@"

