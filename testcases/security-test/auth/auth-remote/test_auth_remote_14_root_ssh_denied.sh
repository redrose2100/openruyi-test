#!/usr/bin/bash

# Copyright (c) 2026. openRuyi contributors. ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.

# #############################################
# @Author    :   openruyi-autotest
# @Contact   :   openruyi@osssc.ac.cn
# @Date      :   2026-12-21
# @License   :   Mulan PSL v2
# @Desc      :   Security test: root cannot log in over ssh with batch mode (PermitRootLogin no takes effect)
# @TC        :   TC-SEC-AR-14
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=120
TEST_DIR="/tmp/security_auth_remote_14_root_ssh_denied"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"

    if ! timeout 30 rpm -q openssh-server >/dev/null 2>&1 && ! timeout 30 rpm -q --whatprovides openssh-server >/dev/null 2>&1; then
        LOG_ERROR "前置校验失败: 镜像未装 openssh-server (期望 rpm -q openssh-server 成功, 实测: $(timeout 30 rpm -q openssh-server 2>&1 | tr '\n' ' '))"
        exit 1
    fi
    if [ "$(timeout 10 id -u)" -ne 0 ]; then
        LOG_ERROR "前置校验失败: 本用例必须以 root 身份运行才能验证 PermitRootLogin no 的实效 (期望 uid=0, 实测 uid=$(timeout 10 id -u))"
        exit 1
    fi
    # 镜像默认可能不带 ssh 客户端；本用例拿宿主 ssh 做"root 登录被拒"的对照，
    # 缺了就装（ssh 由 openssh-clients 提供），装完必须再复核一次。
    install_rc=0
    if ! command -v ssh >/dev/null 2>&1; then
        (DNF_INSTALL "openssh-clients") || install_rc=$?
        LOG_WARN "ssh 客户端缺失, 尝试安装 openssh-clients (DNF_INSTALL rc=${install_rc})"
    fi
    if ! command -v ssh >/dev/null 2>&1; then
        LOG_ERROR "前置校验失败: ssh 客户端不存在 (期望 openssh-clients 提供 ssh, 实测 command -v ssh 为空, DNF_INSTALL openssh-clients rc=${install_rc}); dnf list --available openssh-clients 原文: $(timeout 60 dnf list --available openssh-clients 2>&1)"
        exit 1
    fi
    LOG_INFO "ssh 客户端: $(command -v ssh) ($(timeout 10 ssh -V 2>&1 | head -n 1))"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    # BatchMode=yes 关掉交互式口令/私钥口令询问，只保留非交互认证方式：
    # PermitRootLogin no 生效时，root 无论有没有可用凭据都必须被拒绝。
    # 不改 sshd_config 制造条件，只使用镜像自带的生效配置。
    timeout 40 ssh -o BatchMode=yes -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null \
        -o ConnectTimeout=10 localhost true >"${TEST_DIR}/ssh.out" 2>"${TEST_DIR}/ssh.err"
    ssh_rc=$?
    LOG_INFO "ssh -o BatchMode=yes localhost true 退出码: ${ssh_rc}"
    if [ -s "${TEST_DIR}/ssh.err" ]; then
        # 整份 stderr 一次输出：日志调用数不随行数增长。
        LOG_INFO "ssh stderr ($(wc -l <"${TEST_DIR}/ssh.err") 行):"$'\n'"$(sed 's|^|ssh stderr: |' "${TEST_DIR}/ssh.err")"
    else
        LOG_WARN "ssh stderr 为空, 没有可记录的失败原因行"
    fi

    # 要求同时满足：非零退出码 + 失败原因是认证被拒。
    # 只看退出码会把 "Connection refused"(sshd 未监听) 也算过，属于假绿。
    test "${ssh_rc}" -ne 0 && grep -q 'Permission denied' "${TEST_DIR}/ssh.err"
    CHECK_RESULT $? 0 0 "root 以 BatchMode 登录 localhost 期望失败并输出 'Permission denied', 实测 rc=${ssh_rc} stderr='$(tr '\n' ' ' <"${TEST_DIR}/ssh.err" | head -c 500)'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
