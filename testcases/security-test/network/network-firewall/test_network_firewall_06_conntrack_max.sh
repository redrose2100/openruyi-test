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
# @Desc      :   Security test: net.netfilter.nf_conntrack_max is at least 65536
# @TC        :   TC-SEC-NF-06
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=180
TEST_DIR="/tmp/security_network_firewall_06_conntrack_max"
KEY=net.netfilter.nf_conntrack_max
MIN_MAX=65536

# 判据：conntrack 表上限 >= 65536。上限过小时，短时连接突发就会把表打满，
# 新连接被丢弃（表现为"网络随机不通"），也给了低成本 DoS 面。
# 键不存在时先 modprobe nf_conntrack（状态防火墙未加载时确实没有这个键），
# 加载后仍没有就判红——镜像缺 conntrack 支持是前置缺口，不判跳过。
# 结果落在 READ_KEY_VALUE / READ_KEY_RC 两个全局变量里：不能写成 value=$(read_key)，
# 那样函数体在子 shell 里跑，sysctl 的退出码传不回调用方，键缺失会被当成读成功。
function read_key() {
    READ_KEY_RC=1
    READ_KEY_VALUE=""
    timeout 20 sysctl -n "${KEY}" >"${TEST_DIR}/value.tmp" 2>"${TEST_DIR}/err.tmp"
    READ_KEY_RC=$?
    READ_KEY_VALUE=$(timeout 10 tr -d '[:space:]' <"${TEST_DIR}/value.tmp")
}

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    if [ "$(timeout 10 id -u)" -ne 0 ]; then
        LOG_ERROR "前置校验失败: 需要 root 读/加载 conntrack (期望 uid=0, 实测 uid=$(timeout 10 id -u))"
        exit 1
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    read_key
    value=${READ_KEY_VALUE}
    read_rc=${READ_KEY_RC}
    modprobe_rc="not-run"
    if [ "${read_rc}" -ne 0 ] || [ -z "${value}" ]; then
        timeout 30 modprobe nf_conntrack >"${TEST_DIR}/modprobe.out" 2>&1
        modprobe_rc=$?
        LOG_WARN "${KEY} 初始不可读(rc=${read_rc}), modprobe nf_conntrack rc=${modprobe_rc} 输出='$(timeout 10 tr '\n' ' ' <"${TEST_DIR}/modprobe.out")'"
        read_key
        value=${READ_KEY_VALUE}
        read_rc=${READ_KEY_RC}
    fi
    LOG_INFO "sysctl -n ${KEY} = '${value:-<空>}' (rc=${read_rc}, modprobe_rc=${modprobe_rc})"

    verdict=0
    [ "${read_rc}" -eq 0 ] || verdict=1
    case "${value}" in
        '' | *[!0-9]*) verdict=1 ;;
        *) [ "${value}" -ge "${MIN_MAX}" ] || verdict=1 ;;
    esac

    test "${verdict}" -eq 0
    CHECK_RESULT $? 0 0 "object=${KEY} expected >= ${MIN_MAX} actual '${value:-<键不存在>}'(rc=${read_rc}, modprobe_rc=${modprobe_rc}) stderr='$(timeout 10 tr '\n' ' ' <"${TEST_DIR}/err.tmp")'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
