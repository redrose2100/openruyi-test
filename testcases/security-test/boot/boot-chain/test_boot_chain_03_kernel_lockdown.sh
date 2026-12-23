#!/usr/bin/bash

# Copyright (c) 2026. openRuyi contributors. ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY, OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.

# #############################################
# @Author    :   openruyi-autotest
# @Contact   :   openruyi@osssc.ac.cn
# @Date      :   2026-12-23
# @License   :   Mulan PSL v2
# @Desc      :   Security test: kernel lockdown is active in integrity or confidentiality mode (/sys/kernel/security/lockdown)
# @TC        :   TC-SEC-BC-03
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60

TEST_DIR="/tmp/sec_boot_chain_03_kernel_lockdown"
LOCKDOWN_FILE="/sys/kernel/security/lockdown"

# 取值形如 "none [integrity] confidentiality"，方括号内是**当前生效**的模式。
# 通过口径：integrity 或 confidentiality。none 判红；文件不存在说明缺 lockdown
# 能力（内核未编译 CONFIG_SECURITY_LOCKDOWN_LSM 或 securityfs 未挂），同样判红。

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    if [ -r "${LOCKDOWN_FILE}" ]; then
        raw=$(timeout 10 tr -d '\000\r\n' <"${LOCKDOWN_FILE}" 2>"${TEST_DIR}/read.err")
        read_rc=$?
        if [ "${read_rc}" -ne 0 ]; then
            LOG_ERROR "前置校验失败: 读取 ${LOCKDOWN_FILE} 失败 (期望 rc=0, 实测 rc=${read_rc}): $(tr '\n' ' ' <"${TEST_DIR}/read.err" | head -c 300)"
            exit 1
        fi
        level=$(printf '%s' "${raw}" | grep -oE '\[[a-z]+\]' | tr -d '[]')
        state=${level:-unparsed:${raw}}
    else
        state="missing-file"
        raw=""
    fi

    case "${state}" in
        integrity | confidentiality) lockdown_ok=1 ;;
        *) lockdown_ok=0 ;;
    esac
    if [ "${lockdown_ok}" -eq 0 ]; then
        LOG_ERROR "lockdown 未生效: state=${state} (原文 '${raw}'); securityfs: $(mount 2>/dev/null | grep -c 'securityfs') 处挂载; ls /sys/kernel/security: $(ls -1 /sys/kernel/security 2>&1 | tr '\n' ' ' | head -c 300)"
    fi
    LOG_INFO "object=${LOCKDOWN_FILE} 原文='${raw}' 生效模式=${state}"

    [ "${lockdown_ok}" -eq 1 ]
    result=$?
    CHECK_RESULT "${result}" 0 0 "object=/sys/kernel/security/lockdown expected 生效模式 integrity 或 confidentiality actual state=${state} 原文='${raw}' (文件不存在即缺 lockdown 能力, 不按跳过处理)" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
