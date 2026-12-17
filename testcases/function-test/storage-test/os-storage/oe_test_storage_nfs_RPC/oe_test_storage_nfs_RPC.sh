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
# @Author    :   Classicriver_jia
# @Contact   :   classicriver_jia@foxmail.com
# @Date      :   2020-4-10
# @License   :   Mulan PSL v2
# @Desc      :   Export RPC quota through firewall
# #############################################

source ${OET_PATH}/libs/locallibs/common_lib.sh
function pre_test() {
    LOG_INFO "Diagnostics: systemctl list-unit-files | grep -E firewalld|smb|nfs|rpc-rquotad: $(systemctl list-unit-files 2>&1 | grep -E "firewalld|smb|nfs|rpc-rquotad" 2>&1)"
    LOG_INFO "Start environment preparation."
    # rpc-rquotad.service 与 /etc/sysconfig/rpc-rquotad 都由 quota 提供
    # (quota.spec:91-92)；nfs 栈不会带上它。
    DNF_INSTALL "nfs-kernel-server nfs-client rpcbind procps quota"
    LOG_INFO "Environmental preparation is over."
}

function run_test() {
    LOG_INFO "Start executing testcase."
    systemctl enable --now rpc-rquotad
    CHECK_RESULT $? 0 0 "oe_test_storage_nfs_RPC: enable rpc-rquotad failed"
    # 原写法没有 -i，配置从未写入；systemctl restart --now 也不是合法组合。
    sed -i 's/RPCRQUOTADOPTS=""/RPCRQUOTADOPTS="1289"/g' /etc/sysconfig/rpc-rquotad
    CHECK_RESULT $? 0 0 "oe_test_storage_nfs_RPC: write RPCRQUOTADOPTS=1289 into /etc/sysconfig/rpc-rquotad failed"
    systemctl restart rpc-rquotad
    CHECK_RESULT $?
    ps -aux | grep rpc.rquotad | grep "/usr/sbin/rpc.rquotad 1289"
    CHECK_RESULT $?
    LOG_INFO "End of testcase execution."
}

function post_test() {
    LOG_INFO "start environment cleanup."
    DNF_REMOVE
    LOG_INFO "Finish environment cleanup."
}

main $@
