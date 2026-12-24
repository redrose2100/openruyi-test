#!/usr/bin/bash

# Copyright (c) 2025. Huawei Technologies Co.,Ltd.ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more detaitest -f.

# #############################################
# @Author    :   liujingjing
# @Contact   :   liujingjing25812@163.com
# @Date      :   2025/6/26
# @License   :   Mulan PSL v2
# @Desc      :   Test clamonacc.service restart
# #############################################

source "${OET_PATH}/testcases/function-test-mugen/pkgs-test/common/common_lib.sh"

function pre_test() {
    LOG_INFO "Start environmental preparation."
    DNF_INSTALL "clamav* clamav procps"
    # 原脚本写 /etc/clamd.d/scan.conf，该文件在 openRuyi 不存在
    # （clamav.spec:164 只有 /etc/clamav/clamd.conf）。
    cp -f /etc/clamav/clamd.conf /etc/clamav/clamd.conf.bak
    # clamav.sysusers 建的是 vscan 用户（clamav.spec:127），不存在 clamscan；
    # 227 里 clamd 因 "Can't get information about user clamscan" 直接退出。
    echo "LogSyslog yes
TCPSocket 3310
TCPAddr ${NODE1_IPV4}
User vscan
OnAccessIncludePath /home" >/etc/clamav/clamd.conf
    # clamd 必须有签名库才能起来，否则 clamonacc 连不上 3310。
    if ! compgen -G "/var/lib/clamav/main.*" >/dev/null && ! compgen -G "/var/lib/clamav/daily.*" >/dev/null; then
        freshclam --quiet || LOG_WARN "freshclam failed to seed the signature database"
    fi
    systemctl start clamd.service
    for _i in $(seq 1 30); do
        (exec 3<>/dev/tcp/127.0.0.1/3310) 2>/dev/null && break
        sleep 1
    done
    LOG_INFO "End of environmental preparation!"
}

function run_test() {
    LOG_INFO "Start testing..."
    test_execution clamonacc.service
    test_reload clamonacc.service
    LOG_INFO "Finish test!"
}

function post_test() {
    LOG_INFO "start environment cleanup."
    systemctl stop clamonacc.service
    systemctl stop clamd.service
    if [ -f /etc/clamav/clamd.conf.bak ]; then
        mv -f /etc/clamav/clamd.conf.bak /etc/clamav/clamd.conf
    fi
    DNF_REMOVE "$@"
    LOG_INFO "Finish environment cleanup!"
}

main "$@"
