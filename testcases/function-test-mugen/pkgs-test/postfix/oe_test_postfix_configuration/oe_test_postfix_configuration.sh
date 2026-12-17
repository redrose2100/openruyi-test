#!/usr/bin/bash

# Copyright (c) 2022 Huawei Technologies Co.,Ltd.ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.

# #############################################
# @Author    :   liliqi
# @Contact   :   liliqi@uniontech.com
# @Date      :   2022-09-09
# @License   :   Mulan PSL v2
# @Desc      :   postfix configuration and status query
# ############################################

source "$OET_PATH/libs/locallibs/common_lib.sh"

function pre_test() {
    LOG_INFO "Start environment preparation."
    DNF_INSTALL "postfix"
    LOG_INFO "End of environmental preparation!"
}

function run_test() {
    LOG_INFO "[case-timing] start $(date +%s) $(date +%FT%T)"
    trap 'LOG_INFO "[case-timing] end $(date +%s) $(date +%FT%T) exit=$?"' EXIT
    LOG_INFO "Start testing..."
    systemctl start postfix.service
    CHECK_RESULT $? 0 0 "start fail"
    systemctl status postfix.service | grep "Active: active"
    CHECK_RESULT $? 0 0 "postfix not active"
    postconf -n | grep "mail_owner = postfix"
    CHECK_RESULT $? 0 0 "check fail"
    LOG_INFO "Diagnostics: postconf -m: $(postconf -m 2>&1)"
    LOG_INFO "Diagnostics: postconf -a: $(postconf -a 2>&1)"
    LOG_INFO "Diagnostics: rpm -q postfix: $(rpm -q postfix 2>&1)"
    LOG_INFO "Diagnostics: postconf mail_version: $(postconf mail_version 2>&1)"
    postconf -m | grep mysql
    CHECK_RESULT $? 0 0 "check fail"
    LOG_INFO "Finish test!"

}

function post_test() {
    LOG_INFO "start environment cleanup."
    DNF_REMOVE
    LOG_INFO "Finish environment cleanup!"
}

main $@

