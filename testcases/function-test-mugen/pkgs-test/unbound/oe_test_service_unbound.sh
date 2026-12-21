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
# @Desc      :   Test unbound.service restart
# #############################################

source "${OET_PATH}/testcases/function-test-mugen/pkgs-test/common/common_lib.sh"

function pre_test() {
    LOG_INFO "Start environmental preparation."
    DNF_INSTALL "unbound"
    [ -f /etc/resolv.conf-bak ] || cp /etc/resolv.conf /etc/resolv.conf-bak
    echo "nameserver 127.0.0.1" > /etc/resolv.conf
    service=unbound.service
    log_time=$(date '+%Y-%m-%d %T')
    # systemctl 会给路径加单引号，先剥掉，find 才能按空格拆成独立参数
    symlink_file=$(systemctl enable "${service}" 2>&1 | awk '{print $3}' | tr -d "'")
    LOG_INFO "End of environmental preparation!"
}

function run_test() {
    LOG_INFO "[case-timing] start $(date +%s) $(date +%FT%T)"
    trap 'LOG_INFO "[case-timing] end $(date +%s) $(date +%FT%T) exit=$?"' EXIT
    LOG_INFO "Start testing..."
    systemctl restart "${service}"
    CHECK_RESULT $? 0 0 "${service} restart failed"
    systemctl stop "${service}"
    CHECK_RESULT $? 0 0 "${service} stop failed"
    systemctl start "${service}"
    CHECK_RESULT $? 0 0 "${service} start failed"
    systemctl status "${service}" | grep "Active" | grep "active (running)"
    CHECK_RESULT $? 0 0 "${service} start failed"
    # symlink_file 可能是空格分隔的多个路径，不能加引号，否则 find 只看到一个参数
    find ${symlink_file}
    CHECK_RESULT $? 0 0 "${service} enable failed"
    systemctl disable "${service}"
    find ${symlink_file}
    CHECK_RESULT $? 0 1 "${service} disable failed"
    journalctl --since "${log_time}" -u "${service}" | grep -i "fail\|error" | grep -v "no errors"
    CHECK_RESULT $? 0 1 "There is an error message for the log of ${service}"
    systemctl start ${service}
    sed -i 's\ExecStart=/usr/sbin/unbound\ExecStart=/usr/sbin/unbound -v\g' /usr/lib/systemd/system/${service}
    systemctl daemon-reload
    systemctl reload ${service}
    CHECK_RESULT $? 0 0 "${service} reload failed"
    systemctl status ${service} | grep "Active: active"
    CHECK_RESULT $? 0 0 "${service} reload causes the service status to change"
    LOG_INFO "Finish test!"
}

function post_test() {
    LOG_INFO "start environment cleanup."
    [ -f /etc/resolv.conf-bak ] && \cp /etc/resolv.conf-bak /etc/resolv.conf
    sed -i 's\ExecStart=/usr/sbin/unbound -v\ExecStart=/usr/sbin/unbound\g' /usr/lib/systemd/system/${service}
    systemctl daemon-reload
    systemctl reload ${service}
    systemctl stop ${service}
    DNF_REMOVE "$@"
    LOG_INFO "Finish environment cleanup!"
}

main "$@"
