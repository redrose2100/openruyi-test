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
# @Desc      :   Security test: IMA/EVM tooling is installed and an IMA measurement policy is present
# @TC        :   TC-SEC-RI-02
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=300
TEST_DIR="/tmp/sec_rootfs_integrity_02_ima_policy"

# 判据（前置缺失判红，不判跳过）：
#   A ima-evm-utils 的 evmctl 可用（缺失先 DNF_INSTALL；装不上判红并带 dnf 原文）；
#   B IMA 测量策略存在：`/etc/ima/ima-policy` 存在，或
#     `/sys/kernel/security/ima/policy` 可读且非空（后者 = IMA 已启用并有生效策略）。
# 只声明装包不算通过：策略面取不到就说明 IMA 没在测量。同时打印
#   ascii_runtime_measurements 的行数与 securityfs 的挂载状态，便于区分
#   "没装工具" 与 "内核没开 IMA"。

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    if [ "$(timeout 10 id -u)" -ne 0 ]; then
        LOG_ERROR "前置校验失败: 需要 root 读取 securityfs 的 IMA 策略 (期望 uid=0, 实测 uid=$(timeout 10 id -u))"
        exit 1
    fi
    if ! command -v evmctl >/dev/null 2>&1; then
        install_rc=0
        (DNF_INSTALL "ima-evm-utils") || install_rc=$?
        LOG_WARN "evmctl 缺失, DNF_INSTALL \"ima-evm-utils\" rc=${install_rc}"
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    evmctl_path=$(command -v evmctl 2>/dev/null)
    evmctl_version=""
    if [ -n "${evmctl_path}" ]; then
        evmctl_version=$(timeout 20 evmctl --version 2>&1 | head -n 1)
        LOG_INFO "evmctl: ${evmctl_path} ${evmctl_version}"
    else
        LOG_ERROR "前置缺失: evmctl 不可用 (期望 ima-evm-utils 提供, 实测 command -v evmctl 为空); rpm -q --whatprovides evmctl 原文: $(timeout 30 rpm -q --whatprovides evmctl 2>&1 | tr '\n' '|'); dnf list --available ima-evm-utils 原文: $(timeout 60 dnf list --available ima-evm-utils 2>&1 | tr '\n' '|')"
    fi

    etc_policy="/etc/ima/ima-policy"
    sys_policy="/sys/kernel/security/ima/policy"
    # "文件存在" 不等于 "取到策略值"：存在但读不出来按 unreadable 判红，
    # 读出来才记字节数，字节数原样进日志。
    etc_state="absent"
    etc_policy_bytes=0
    etc_read_rc=1
    if [ -e "${etc_policy}" ]; then
        timeout 10 cat "${etc_policy}" >"${TEST_DIR}/etc_policy.txt" 2>"${TEST_DIR}/etc_policy.err"
        etc_read_rc=$?
        if [ "${etc_read_rc}" -eq 0 ]; then
            etc_state="present"
        else
            etc_state="unreadable"
        fi
        etc_policy_bytes=$(timeout 10 stat -c '%s' "${TEST_DIR}/etc_policy.txt" 2>/dev/null)
        case "${etc_policy_bytes}" in
            '' | *[!0-9]*) etc_policy_bytes=0 ;;
        esac
    fi
    sys_state="absent"
    sys_policy_bytes=0
    if [ -e "${sys_policy}" ]; then
        timeout 10 cat "${sys_policy}" >"${TEST_DIR}/sys_policy.txt" 2>"${TEST_DIR}/sys_policy.err"
        cat_rc=$?
        sys_policy_bytes=$(timeout 10 stat -c '%s' "${TEST_DIR}/sys_policy.txt" 2>/dev/null)
        case "${sys_policy_bytes}" in
            '' | *[!0-9]*) sys_policy_bytes=0 ;;
        esac
        if [ "${cat_rc}" -eq 0 ]; then
            sys_state="present"
        else
            sys_state="unreadable"
        fi
    fi

    measure_lines=0
    if [ -r /sys/kernel/security/ima/ascii_runtime_measurements ]; then
        measure_lines=$(timeout 20 wc -l < /sys/kernel/security/ima/ascii_runtime_measurements 2>/dev/null | tr -d '[:space:]')
    fi
    securityfs=$(timeout 10 mount 2>/dev/null | grep -c 'securityfs')
    LOG_INFO "IMA 策略面: ${etc_policy}=${etc_state} (${etc_policy_bytes} 字节, cat rc=${etc_read_rc}); ${sys_policy}=${sys_state} (${sys_policy_bytes} 字节); measurements 行数=${measure_lines}; securityfs 挂载数=${securityfs}"
    # 读不到的文件不打印 "No such file" 噪声：head 按文件名读，缺失时静默。
    LOG_INFO "etc_policy 内容: $(head -c 500 "${TEST_DIR}/etc_policy.txt" 2>/dev/null | tr '\n' '|')"
    LOG_INFO "sys_policy 内容: $(head -c 500 "${TEST_DIR}/sys_policy.txt" 2>/dev/null | tr '\n' '|')"

    policy_ok=0
    if [ "${etc_state}" = "present" ] || { [ "${sys_state}" = "present" ] && [ "${sys_policy_bytes}" -gt 0 ]; }; then
        policy_ok=1
    elif [ "${etc_state}" = "unreadable" ]; then
        LOG_ERROR "取不到值: ${etc_policy} 存在但读取失败 (期望可读, 实测 cat rc=${etc_read_rc} stderr: $(head -c 300 "${TEST_DIR}/etc_policy.err" 2>/dev/null | tr '\n' '|')); ${sys_policy}=${sys_state} (${sys_policy_bytes} 字节)"
    else
        LOG_ERROR "IMA 测量策略缺失: 期望 ${etc_policy} 存在或 ${sys_policy} 可读且非空 (实测 etc=${etc_state} sys=${sys_state} bytes=${sys_policy_bytes}); /sys/kernel/security/ima 目录: $(timeout 10 ls -1 /sys/kernel/security/ima 2>&1 | tr '\n' '|' | head -c 400); securityfs 挂载数=${securityfs}"
    fi

    [ -n "${evmctl_path}" ] && [ "${policy_ok}" -eq 1 ]
    result=$?
    CHECK_RESULT "${result}" 0 0 "object=IMA/EVM 工具与测量策略 expected evmctl 可用且 IMA 策略存在 actual evmctl='${evmctl_path}' version='${evmctl_version}' etc_policy=${etc_state}(${etc_policy_bytes}B) sys_policy=${sys_state}(${sys_policy_bytes}B) measurements=${measure_lines}" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
