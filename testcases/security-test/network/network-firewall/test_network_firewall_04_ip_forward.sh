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
# @Desc      :   Security test: net.ipv4.ip_forward is disabled (0) on the default install
# @TC        :   TC-SEC-NF-04
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=120
TEST_DIR="/tmp/security_network_firewall_04_ip_forward"

# 判据：sysctl -n net.ipv4.ip_forward 的生效值必须是 0（默认安装只做主机，不做路由器）。
# 键不存在同样判红：内核缺这个键说明镜像的 sysctl 面不完整（前置缺失本身就是被测问题）。
# 若某发行版有意把转发打开（例如带路由/容器网关角色），必须由 spec 明确并在用例里
# 显式基线化——当前 openRuyi 26.11 默认实测为 0，所以这里直接断言 0。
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

    timeout 20 sysctl -n net.ipv4.ip_forward >"${TEST_DIR}/value.out" 2>"${TEST_DIR}/value.err"
    sysctl_rc=$?
    value=$(timeout 10 tr -d '[:space:]' <"${TEST_DIR}/value.out")
    LOG_INFO "sysctl -n net.ipv4.ip_forward rc=${sysctl_rc} 值='${value}' stderr='$(timeout 10 tr '\n' ' ' <"${TEST_DIR}/value.err")'"

    verdict=0
    [ "${sysctl_rc}" -eq 0 ] || verdict=1
    [ "${value}" = "0" ] || verdict=1

    test "${verdict}" -eq 0
    CHECK_RESULT $? 0 0 "object=net.ipv4.ip_forward expected 0 actual '${value:-<键不存在或读失败>}'(sysctl rc=${sysctl_rc}) stderr='$(timeout 10 tr '\n' ' ' <"${TEST_DIR}/value.err")'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
