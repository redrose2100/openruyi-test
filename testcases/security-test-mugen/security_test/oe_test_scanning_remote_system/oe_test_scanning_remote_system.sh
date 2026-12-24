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
# @Author    :   huyahui
# @Contact   :   huyahui8@163.com
# @Date      :   2020/04/25
# @License   :   Mulan PSL v2
# @Desc      :   Scanning remote system vulnerabilities
# #############################################
# shellcheck disable=SC2034,SC1090

source "$OET_PATH/libs/locallibs/common_lib.sh"
function pre_test() {
    LOG_INFO "Start environmental preparation."
    DNF_INSTALL "expect scap-security-guide openscap"
    DNF_INSTALL "openscap scap-security-guide" 2
    # oscap-ssh 内部会调用 ssh，运行器默认未预装 openssh-clients，
    # 否则会报 Cannot find ssh, please install the OpenSSH client.
    DNF_INSTALL "openssh-clients"
    # 预算依据（task 227 / 2026-12-23 日志）：同套 oe_test_scanning_system 在本地对同一份
    # ssg-ol7-oval.xml 做 oval eval 实测 14:07:51→14:59:30（51.6 分钟）；本例走 oscap-ssh
    # 扫 node2，pre_test 12 分钟，评估一直跑到 3615s（60m+宽限）仍在输出 Definition 行。
    # 60 分钟不够，按「本地实测 52 分钟 ×2 + pre_test」抬到 120 分钟；内层 oscap-ssh
    # 限时 6000s，卡住也能在预算内判红。
    EXECUTE_T="120m"
    LOG_INFO "End of environmental preparation!"
}

function run_test() {
    LOG_INFO "Start executing testcase."
    expect -c"
	set timeout 6300
    spawn timeout 6000 oscap-ssh ${NODE2_USER}@${NODE2_IPV4} 22 oval eval --report /root/remote-vulnerability.html /usr/share/xml/scap/ssg/content/ssg-ol7-oval.xml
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
    if [ ! -s /root/remote-vulnerability.html ]; then
        LOG_ERROR "oscap-ssh wrote no report within the 6000s cap (see the oscap output above)"
    fi
    grep oscap /root/remote-vulnerability.html
    CHECK_RESULT $? 0 0 "exec 'oscap-ssh' failed"
    LOG_INFO "Finish testcase execution."
}

function post_test() {
    LOG_INFO "start environment cleanup."
    DNF_REMOVE 2 "$@"
    DNF_REMOVE "$@"
    dnf install python3-paramiko -y
    rm -rf /root/remote-vulnerability.html
    LOG_INFO "Finish environment cleanup!"
}

main "$@"
