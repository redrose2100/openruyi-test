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
# @Author    :   xuchunlin
# @Contact   :   xcl_job@163.com
# @Date      :   2020.04-09
# @License   :   Mulan PSL v2
# @Desc      :   User password modification_current user
# ############################################
source ${OET_PATH}/libs/locallibs/common_lib.sh
function pre_test() {
    LOG_INFO "Start environment preparation."
    DNF_INSTALL "openssh-clients selinux-tools"
    useradd test26
    passwd test26 <<EOF
${NODE1_PASSWORD}
${NODE1_PASSWORD}
EOF
    LOG_INFO "Environmental preparation is over."
}
# 多机地址的第一条断言：目标机 10.x 必须能用密码 ssh 进去。不可达不许当通过、
# 不许跳过，直接判红，并把 ssh 的真实 stderr 与本机 ip addr/ip route 打进日志。
function assert_node_reachable() {
    local out err rc
    err=$(mktemp)
    out=$(SSH_CMD "echo MUGEN_NODE1_OK" "${NODE1_IPV4}" "${NODE1_PASSWORD}" 2>"${err}")
    rc=$?
    LOG_INFO "node1 (${NODE1_IPV4}) ssh probe: rc=${rc} stdout=$(printf '%s' "${out}" | tr '\n' '|') stderr=$(tr '\n' '|' <"${err}")"
    if ! printf '%s' "${out}" | grep -q "MUGEN_NODE1_OK"; then
        LOG_ERROR "node1 ${NODE1_IPV4} rejected the ssh probe (rc=${rc})."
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
    LOG_INFO "Start executing testcase!"
    assert_node_reachable
    CHECK_RESULT $? 0 0 "node1 ${NODE1_IPV4} is unreachable over ssh, the remote copy cannot be verified"
    echo test >/home/tmp
    su test26 -c "mkdir -p /tmp/tmp26"
    CHECK_RESULT $?
    # expect 不取子进程退出码时恒返回 0，scp 失败会被记成成功（本用例历史上就是
    # 这样把 /tmp 里没有文件的问题拖到后面才暴露）。这里 catch wait 取真实 rc，
    # 并把 expect 的整段输出带进失败消息。
    scp_out=$(expect -c "
        set timeout 60
        spawn scp /home/tmp test26@${NODE1_IPV4}:/tmp/tmp26
        expect {
                \"*)?\"  {
                        send \"yes\r\"
                        exp_continue
                }
                \"*assword:*\"  {
                        send \"${NODE1_PASSWORD}\r\"
                        exp_continue
                }
                timeout { exit 124 }
                eof { }
        }
        expect eof
        catch wait result
        exit [lindex \$result 3]
" 2>&1)
    CHECK_RESULT $? 0 0 "The scp to ${NODE1_IPV4}:/tmp/tmp26 failed: $(printf '%s' "${scp_out}" | tr '\n' '|')"
    remote_ls=$(SSH_CMD "ls -la /tmp/tmp26" "${NODE1_IPV4}" "${NODE1_PASSWORD}" 2>&1)
    SSH_CMD "test -s /tmp/tmp26/tmp" "${NODE1_IPV4}" "${NODE1_PASSWORD}"
    CHECK_RESULT $? 0 0 "The remote copy /tmp/tmp26/tmp is missing on ${NODE1_IPV4}; ls -la /tmp/tmp26: $(printf '%s' "${remote_ls}" | tr '\n' '|')"
    test -s /home/tmp
    CHECK_RESULT $? 0 0 "The local source file /home/tmp is missing or empty"
    LOG_INFO "End of testcase execution!"
}

function post_test() {
    LOG_INFO "start environment cleanup."
    userdel -r test26
    rm -rf /tmp/tmp26 /home/tmp
    LOG_INFO "Finish environment cleanup."
}

main $@
