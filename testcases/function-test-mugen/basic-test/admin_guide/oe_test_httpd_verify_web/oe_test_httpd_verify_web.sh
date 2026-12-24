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
# @Author    :   Classicriver_jia
# @Contact   :   classicriver_jia@foxmail.com
# @Date      :   2020.4-9
# @License   :   Mulan PSL v2
# @Desc      :   Verify that the web service is successfully built
# #############################################
source ${OET_PATH}/libs/locallibs/common_lib.sh
function pre_test() {
    LOG_INFO "Start environment preparation."
    DNF_INSTALL "httpd inetutils firewalld openssh-clients"
    LOG_INFO "ssh: $(command -v ssh || echo missing)"
    systemctl start httpd
    systemctl start firewalld
    LOG_INFO "Environmental preparation is over."
}

# 多机用例的第一条断言：远端 node2 必须连得上。连不上不许当通过、不许跳过，
# 直接判红，并把 ssh 的真实 stderr 与本机 ip addr/ip route 一起打进日志。
function assert_node2_reachable() {
    local out err rc
    err=$(mktemp)
    out=$(P_SSH_CMD --node 2 --cmd "echo MUGEN_NODE2_OK" 2>"${err}")
    rc=$?
    LOG_INFO "node2 (${NODE2_IPV4}) reachability probe: rc=${rc} stdout=$(printf '%s' "${out}" | tr '\n' '|') stderr=$(tr '\n' '|' <"${err}")"
    if ! printf '%s' "${out}" | grep -q "MUGEN_NODE2_OK"; then
        LOG_ERROR "node2 ${NODE2_IPV4} rejected the ssh probe (rc=${rc})."
        LOG_ERROR "ssh stderr: $(tr '\n' '|' <"${err}")"
        LOG_ERROR "this host addresses: $(ip -o addr 2>&1 | tr '\n' '|')"
        LOG_ERROR "this host routes: $(ip route 2>&1 | tr '\n' '|')"
        rm -f "${err}"
        return 1
    fi
    rm -f "${err}"
    return 0
}

function run_test() {
    LOG_INFO "Start executing testcase."
    ifconfig
    CHECK_RESULT $?
    firewall-cmd --add-service=http --permanent | grep success
    CHECK_RESULT $?
    firewall-cmd --reload | grep success
    CHECK_RESULT $?
    assert_node2_reachable
    CHECK_RESULT $? 0 0 "node2 ${NODE2_IPV4} is unreachable, the web page cannot be fetched from it"
    python3 -m http.server 8080 &
    # 判据不变（curl 必须成功），只是把 curl 的 stdout/stderr 一起带进失败消息：
    # 连接被拒、被防火墙 drop、名称解析失败都要能一眼看出是哪一种。
    curl_out=$(SSH_CMD "curl -S http://${NODE1_IPV4}" "${NODE2_IPV4}" "${NODE2_PASSWORD}" "${NODE2_USER}" 2>&1)
    CHECK_RESULT $? 0 0 "curl http://${NODE1_IPV4} from node2 ${NODE2_IPV4} failed: $(printf '%s' "${curl_out}" | tr '\n' '|')"
    LOG_INFO "End of testcase execution."
}

function post_test() {
    LOG_INFO "start environment cleanup."
    kill -9 $(pgrep -f http.server)
    DNF_REMOVE
    LOG_INFO "Finish environment cleanup."
}

main $@
