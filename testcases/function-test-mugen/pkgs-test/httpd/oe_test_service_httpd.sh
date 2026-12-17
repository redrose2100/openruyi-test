#!/usr/bin/bash

# Copyright (c) 2021. Huawei Technologies Co.,Ltd.ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more detaitest -f.

# #############################################
# @Author    :   huangrong
# @Contact   :   1820463064@qq.com
# @Date      :   2020/10/23
# @License   :   Mulan PSL v2
# @Desc      :   Test httpd.service restart
# #############################################

source "../common/common_lib.sh"

function pre_test() {
    LOG_INFO "Start environmental preparation."
    DNF_INSTALL httpd
    LOG_INFO "End of environmental preparation!"
}

function run_test() {
    LOG_INFO "Start testing..."
    test_execution httpd.service
    systemctl start httpd.service
    sed -i 's\ExecStart=/usr/sbin/httpd\ExecStart=/usr/sbin/httpd -e info\g' /usr/lib/systemd/system/httpd.service
    systemctl daemon-reload
    systemctl reload httpd.service
    CHECK_RESULT $? 0 0 "httpd.service reload failed"
    active=0
    for i in $(seq 1 30); do
        [ "$(systemctl is-active httpd.service)" == "active" ] && active=1 && break
        [ "${i}" -eq 30 ] || SLEEP_WAIT 1
    done
    if [ "${active}" -ne 1 ]; then
        LOG_ERROR "httpd.service is not active within 30 seconds after reload"
        while IFS= read -r line; do
            LOG_ERROR "httpd status: ${line}"
        done <<< "$(systemctl status httpd.service 2>&1)"
        while IFS= read -r line; do
            LOG_ERROR "httpd journal: ${line}"
        done <<< "$(journalctl -u httpd.service -n 50 --no-pager 2>&1)"
    fi
    systemctl status httpd.service | grep "Active: active"
    CHECK_RESULT $? 0 0 "httpd.service reload causes the service status to change"
    LOG_INFO "Finish test!"
}

function post_test() {
    LOG_INFO "start environment cleanup."
    sed -i 's\ExecStart=/usr/sbin/httpd -e info\ExecStart=/usr/sbin/httpd\g' /usr/lib/systemd/system/httpd.service
    systemctl daemon-reload
    systemctl reload httpd.service
    systemctl stop httpd.service
    DNF_REMOVE
    LOG_INFO "Finish environment cleanup!"
}

main "$@"
