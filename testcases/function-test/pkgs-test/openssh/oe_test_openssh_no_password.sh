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
# @Desc      :   login wihout password(create authorized_keys)
# #############################################
source "${OET_PATH}/libs/locallibs/common_lib.sh"

function pre_test() {
    LOG_INFO "Start environmental preparation."
    DNF_INSTALL "openssh-clients"
    SSH_CMD "
    mkdir /root/.ssh 
    chmod 700 /root/.ssh 
    " "${NODE2_IPV4}" "${NODE2_PASSWORD}" "${NODE2_USER}"
    LOG_INFO "End of environmental preparation!"
}

function run_test() {
    LOG_INFO "Start to run test."
    expect <<EOF
    spawn ssh-keygen -t rsa
    expect {
        "*save the key*" {
            send "/root/.ssh/id_rsa\n"
        }
    }
    expect {
        "*no passphrase*" {
            send "\n"
        }
    }
    expect {
        "*same passphrase*" {
            send "\n"
        }
    }
    expect eof
EOF
    CHECK_RESULT $?
    # 节点 2 以非 root 用户登录，authorized_keys 必须放在该用户家目录下。
    SSH_CMD "mkdir -p /home/${NODE2_USER}/.ssh; chmod 700 /home/${NODE2_USER}/.ssh" "${NODE2_IPV4}" "${NODE2_PASSWORD}" "${NODE2_USER}"
    SSH_SCP /root/.ssh/id_rsa.pub "${NODE2_USER}"@"${NODE2_IPV4}":/home/"${NODE2_USER}"/.ssh/authorized_keys "${NODE2_PASSWORD}"
    CHECK_RESULT $?
    SSH_CMD "chmod 600 /home/${NODE2_USER}/.ssh/authorized_keys; chown -R ${NODE2_USER}:${NODE2_USER} /home/${NODE2_USER}/.ssh" "${NODE2_IPV4}" "${NODE2_PASSWORD}" "${NODE2_USER}"
    CHECK_RESULT $?
    # 用 BatchMode 直接验证免密登录（非 root 提示符是 $，原来匹配 ]# 的 expect 不适用）。
    ssh -o BatchMode=yes -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null \
        "${NODE2_USER}"@"${NODE2_IPV4}" "ip a" >/tmp/log 2>&1
    CHECK_RESULT $? 0 0 "passwordless ssh to node2 failed"
    grep "inet ${NODE2_IPV4}" /tmp/log
    CHECK_RESULT $?
    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    SSH_CMD "rm -rf /root/.ssh/authorized_keys" "${NODE2_IPV4}" "${NODE2_PASSWORD}" "${NODE2_USER}"
    rm -rf /root/.ssh/id_rsa* /tmp/log
    LOG_INFO "End to restore the test environment."
}

main "$@"
