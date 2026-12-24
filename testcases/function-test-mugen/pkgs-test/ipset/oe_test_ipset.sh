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
# @Desc      :   Test ipset.service restart
# #############################################
#shellcheck disable=SC1091
source "../common/common_lib.sh"

function pre_test() {
    LOG_INFO "Start environmental preparation."
    DNF_INSTALL ipset
    # ipset.service 的 ExecStart 是 `ipset -f /etc/ipset.conf restore`，但 ipset
    # 包没有提供这个文件，服务因此以 exit-code 失败。这里补一个空配置（没有
    # 任何 set 要恢复），用例结束后若为本轮创建则删除。
    ipset_conf_created=false
    if [ ! -f /etc/ipset.conf ]; then
        touch /etc/ipset.conf
        ipset_conf_created=true
    fi
    LOG_INFO "End of environmental preparation!"
}

function run_test() {
    LOG_INFO "Start testing..."
    test_execution ipset.service
    systemctl start ipset.service
    sed -i 's\IPSET_SAVE_ON_RESTART=no\IPSET_SAVE_ON_RESTART=yes\g' /usr/lib/systemd/system/ipset.service
    systemctl daemon-reload
    systemctl reload ipset.service
    CHECK_RESULT $? 0 0 "ipset.service reload failed"
    systemctl status ipset.service | grep "active (exited)"
    CHECK_RESULT $? 0 0 "ipset.service reload causes the service status to change"
    LOG_INFO "Finish test!"
}

function post_test() {
    LOG_INFO "start environment cleanup."
    sed -i 's\IPSET_SAVE_ON_RESTART=yes\IPSET_SAVE_ON_RESTART=no\g' /usr/lib/systemd/system/ipset.service
    systemctl daemon-reload
    systemctl reload ipset.service
    if [ "${ipset_conf_created}" = "true" ]; then
        rm -f /etc/ipset.conf
    fi
    DNF_REMOVE "$@"
    LOG_INFO "Finish environment cleanup!"
}

main "$@"
