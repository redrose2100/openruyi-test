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
# @Date      :   2026-12-23
# @License   :   Mulan PSL v2
# @Desc      :   Security test: ssh host private keys are 0600 root:root and public keys 0644
# @TC        :   TC-SEC-DP-07
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=180
TEST_DIR="/tmp/sec_dataprotect_07_ssh_host_key_modes"

# 判据（stat 取生效权限，不读配置）：
#   /etc/ssh/ssh_host_*_key（私钥）必须 0600 且 root:root；
#   /etc/ssh/ssh_host_*_key.pub（公钥）必须 0644。
# 一份私钥都没有 = 前置缺失（sshd 未生成主机密钥），同样判红：没有密钥就不能做
#   主机身份验证，属被测问题。私钥权限放宽（0640/其他属主）意味着同组/其他账号
#   可以假冒主机，属私钥泄露面。

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    if [ "$(timeout 10 id -u)" -ne 0 ]; then
        LOG_ERROR "前置校验失败: 需要 root 读取 /etc/ssh 下主机密钥 (期望 uid=0, 实测 uid=$(timeout 10 id -u))"
        exit 1
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    priv_list=$(timeout 20 find /etc/ssh -maxdepth 1 -type f -name 'ssh_host_*_key' 2>/dev/null | sort)
    priv_count=$(printf '%s\n' "${priv_list}" | grep -c . )
    pub_list=$(timeout 20 find /etc/ssh -maxdepth 1 -type f -name 'ssh_host_*_key.pub' 2>/dev/null | sort)
    pub_count=$(printf '%s\n' "${pub_list}" | grep -c . )
    LOG_INFO "主机私钥 ${priv_count} 份; 公钥 ${pub_count} 份; /etc/ssh 明细: $(timeout 20 ls -l /etc/ssh 2>&1 | tr '\n' '|' | head -c 800)"

    bad_priv=""
    while IFS= read -r key; do
        [ -n "${key}" ] || continue
        attrs=$(timeout 10 stat -c '%a %U:%G' "${key}" 2>/dev/null)
        LOG_INFO "私钥 ${key}: ${attrs}"
        if [ "${attrs}" != "600 root:root" ]; then
            bad_priv="${bad_priv} ${key}(${attrs})"
        fi
    done <<<"${priv_list}"

    bad_pub=""
    while IFS= read -r key; do
        [ -n "${key}" ] || continue
        attrs=$(timeout 10 stat -c '%a %U:%G' "${key}" 2>/dev/null)
        LOG_INFO "公钥 ${key}: ${attrs}"
        case "${attrs}" in
            "644 root:root" | "644 "*) : ;;
            *) bad_pub="${bad_pub} ${key}(${attrs})" ;;
        esac
    done <<<"${pub_list}"

    if [ "${priv_count}" -eq 0 ]; then
        LOG_ERROR "前置缺失: /etc/ssh 下没有主机私钥 (期望 ssh_host_*_key, 实测 0 份); sshd 状态: $(timeout 20 systemctl is-active sshd 2>&1 | tr '\n' '|'); /etc/ssh 内容: $(timeout 20 ls -1 /etc/ssh 2>&1 | tr '\n' '|' | head -c 400)"
    fi
    if [ -n "${bad_priv}" ]; then
        LOG_ERROR "私钥权限不合规:${bad_priv} (期望 '600 root:root', 逐份 stat 见日志)"
    fi
    if [ -n "${bad_pub}" ]; then
        LOG_ERROR "公钥权限不合规:${bad_pub} (期望 '644 root:root')"
    fi

    [ "${priv_count}" -gt 0 ] && [ -z "${bad_priv}" ] && [ -z "${bad_pub}" ]
    result=$?
    CHECK_RESULT "${result}" 0 0 "object=/etc/ssh 主机密钥权限 expected 私钥 '600 root:root' 且公钥 '644 root:root' (私钥 ${priv_count} 份/公钥 ${pub_count} 份) actual 不合规私钥='${bad_priv:-<none>}' 不合规公钥='${bad_pub:-<none>}'" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
