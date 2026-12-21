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
# @Author    :   huyahui
# @Contact   :   huyahui8@163.com
# @modify    :   wangxiaoya@qq.com
# @Date      :   2022/05/09
# @License   :   Mulan PSL v2
# @Desc      :   View configuration files to ensure security compliance
# #############################################

source "$OET_PATH/libs/locallibs/common_lib.sh"
function pre_test() {
    LOG_INFO "Start environmental preparation."
    if [[ "$(uname -m)" == "riscv64" ]]; then
        DNF_INSTALL "python3-paramiko openscap"
    fi
    DNF_INSTALL "openscap scap-security-guide"
    LOG_INFO "End of environmental preparation!"
}

function run_test() {
    LOG_INFO "[case-timing] start $(date +%s) $(date +%FT%T)"
    trap 'LOG_INFO "[case-timing] end $(date +%s) $(date +%FT%T) exit=$?"' EXIT
    LOG_INFO "Start executing testcase."
    for file in /usr/share/xml/scap/ssg/content/*.xml; do
        echo "$file"
    done
    CHECK_RESULT $?
    # openRuyi 产品由 scap-security-guide 的 2000-add-support-for-openRuyi.patch 提供，
    # 只有 standard 一个 profile（profiles/standard.profile），datastream 为 ssg-openruyi-ds.xml。
    oscap info /usr/share/xml/scap/ssg/content/ssg-openruyi-ds.xml | grep -q 'Ref-Id'
    CHECK_RESULT $? 0 0 "oscap info did not list Ref-Id for the openRuyi standard profile"
    LOG_INFO "diag: openruyi content count=$(ls /usr/share/xml/scap/ssg/content/ 2>/dev/null | grep -c openruyi)"
    oscap info --profile standard /usr/share/xml/scap/ssg/content/ssg-openruyi-ds.xml | grep -i 'Profile.*standard'
    oscap_rc=$?
    LOG_INFO "diag: oscap_rc=$oscap_rc"
    CHECK_RESULT $oscap_rc 0 0 "openruyi standard profile is not available"
    LOG_INFO "Finish testcase execution."
}

function post_test() {
    LOG_INFO "start environment cleanup."
    DNF_REMOVE "$@"
    LOG_INFO "Finish environment cleanup!"
}

main "$@"
