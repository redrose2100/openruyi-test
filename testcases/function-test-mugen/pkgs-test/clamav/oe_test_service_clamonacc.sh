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
    DNF_INSTALL "clamav* clamd procps"
    # 原脚本写 /etc/clamd.d/scan.conf，该文件在 openRuyi 不存在
    # （clamav.spec:164 只有 /etc/clamav/clamd.conf）。
    cp -f /etc/clamav/clamd.conf /etc/clamav/clamd.conf.bak
    echo "LogSyslog yes
TCPSocket 3310
TCPAddr ${NODE1_IPV4}
User clamscan
OnAccessIncludePath /home" >/etc/clamav/clamd.conf
    /usr/sbin/clamd
    LOG_INFO "End of environmental preparation!"
}

function run_test() {
    LOG_INFO "[case-timing] start $(date +%s) $(date +%FT%T)"
    trap 'LOG_INFO "[case-timing] end $(date +%s) $(date +%FT%T) exit=$?"' EXIT
    LOG_INFO "Start testing..."
    test_execution clamonacc.service
    test_reload clamonacc.service
    LOG_INFO "Finish test!"
}

function post_test() {
    LOG_INFO "start environment cleanup."
    systemctl stop clamonacc.service
    pgrep -f clamd | xargs kill -9
    if [ -f /etc/clamav/clamd.conf.bak ]; then
        mv -f /etc/clamav/clamd.conf.bak /etc/clamav/clamd.conf
    fi
    DNF_REMOVE "$@"
    LOG_INFO "Finish environment cleanup!"
}

main "$@"
