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
# @Desc      :   Assess safety compliance for specific benchmarks
# #############################################
# shellcheck disable=SC2119
source "$OET_PATH/libs/locallibs/common_lib.sh"
function pre_test() {
    LOG_INFO "Start environmental preparation."
    # oscap-ssh 在本机 fork ssh(1)，缺 openssh-clients 时它只报
    # "Cannot find ssh, please install the OpenSSH client." 而不说缺包。
    DNF_INSTALL "openscap scap-security-guide openssh-clients"
    DNF_INSTALL "openscap scap-security-guide" 2
    xccdf_path="/usr/share/xml/scap/ssg/content/ssg-ol8-xccdf.xml"
    LOG_INFO "End of environmental preparation!"
}

function run_test() {
    LOG_INFO "[case-timing] start $(date +%s) $(date +%FT%T)"
    trap 'LOG_INFO "[case-timing] end $(date +%s) $(date +%FT%T) exit=$?"' EXIT
    LOG_INFO "Start executing testcase."
    LOG_INFO "Diagnostics: rpm -ql scap-security-guide | grep ssg/content: $(rpm -ql scap-security-guide 2>&1 | grep ssg/content 2>&1)"
    oscap info $xccdf_path | grep -rn "Document type: XCCDF Checklist"
    CHECK_RESULT $?
    oscap info --profile ospp $xccdf_path | grep ospp
    CHECK_RESULT $?
    oscap xccdf eval --report /tmp/report.html --profile ospp $xccdf_path
    CHECK_RESULT $?
    grep OpenSCAP /tmp/report.html >/dev/null
    CHECK_RESULT $?
    expect -c "
        set timeout 300
        spawn oscap-ssh ${NODE2_USER}@${NODE2_IPV4} 22 xccdf eval --report /tmp/remote_report.html $xccdf_path
        expect {
            \"*yes/no*\" {
                send \"yes\\r\"
                exp_continue
            }
            \"s password: \" {
                send \"${NODE2_PASSWORD}\\r\"
                exp_continue
            }
            timeout
        }
    "
    grep OpenSCAP /tmp/remote_report.html >/dev/null
    CHECK_RESULT $?
    LOG_INFO "Finish testcase execution."
}

function post_test() {
    LOG_INFO "start environment cleanup."
    DNF_REMOVE
    SLEEP_WAIT 3
    DNF_REMOVE 2 "openscap scap-security-guide"
    rm -rf /tmp/remote_report.html /tmp/report.html
    dnf install make python3-paramiko -y
    LOG_INFO "Finish environment cleanup!"
}
main "$@"
