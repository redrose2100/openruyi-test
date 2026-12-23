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
# @Desc      :   Security test: ICMP redirect acceptance and emission are disabled on all/default
# @TC        :   TC-SEC-NF-05
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=120
TEST_DIR="/tmp/security_network_firewall_05_icmp_redirects"
KEYS="net.ipv4.conf.all.accept_redirects net.ipv4.conf.default.accept_redirects net.ipv4.conf.all.send_redirects net.ipv4.conf.default.send_redirects"

# 判据：上面 4 个键的生效值必须全为 0（accept 防被劫持改路由，send 防被当成跳板）。
# 全 0 才算过；任一键缺失或非 0 都判红，失败消息逐键给出实测值。
function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    if [ "$(timeout 10 id -u)" -ne 0 ]; then
        LOG_ERROR "前置校验失败: 需要 root 读 sysctl (期望 uid=0, 实测 uid=$(timeout 10 id -u))"
        exit 1
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    : >"${TEST_DIR}/values.txt"
    bad=""
    for key in ${KEYS}; do
        value=$(timeout 20 sysctl -n "${key}" 2>"${TEST_DIR}/err.tmp")
        read_rc=$?
        value=$(printf '%s' "${value}" | timeout 10 tr -d '[:space:]')
        printf '%s=%s(rc=%s)\n' "${key}" "${value:-<空>}" "${read_rc}" >>"${TEST_DIR}/values.txt"
        if [ "${read_rc}" -ne 0 ] || [ "${value}" != "0" ]; then
            bad="${bad} ${key}=${value:-<读失败>}"
        fi
    done
    LOG_INFO "ICMP 重定向相关 sysctl:"$'\n'"$(timeout 10 cat "${TEST_DIR}/values.txt")"

    test -z "${bad}"
    CHECK_RESULT $? 0 0 "object=net.ipv4.conf.{all,default}.{accept,send}_redirects expected 全为 0 actual 不符合:${bad:- 无}; 实测: $(timeout 10 tr '\n' ' ' <"${TEST_DIR}/values.txt")"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
