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
# @Desc      :   Security test: loaded audit rules cover at least one execve, unlink and chmod syscall rule
# @TC        :   TC-SEC-AI-04
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=180

TEST_DIR="/tmp/sec_audit_integrity_04_key_syscall_rules"

# 三个 syscall 是"能追溯攻击动作"的最小集合：
#   execve  执行了什么
#   unlink  删了什么
#   chmod   权限被谁改过
# 判据取内核已加载规则（auditctl -l）里出现的 -S 列表 token，逗号分隔的列表
# （如 `-S chmod,fchmod,fchmodat`）同样算命中，不 grep 配置文件。

KEY_SYSCALLS="execve unlink chmod"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    cmdline=$(timeout 10 tr -d '\000' < /proc/cmdline 2>/dev/null)
    if ! command -v auditctl >/dev/null 2>&1; then
        install_rc=0
        (DNF_INSTALL "audit") || install_rc=$?
        LOG_INFO "DNF_INSTALL audit rc=${install_rc}"
    fi
    if ! command -v auditctl >/dev/null 2>&1; then
        available=$(timeout 60 dnf list --available audit 2>&1 | tr '\n' ' ' | head -c 600)
        LOG_ERROR "前置缺失: auditctl 不可用 (期望 DNF_INSTALL audit 后 command -v auditctl 有输出, 实测为空); dnf list --available audit 原文: ${available}; cmdline: ${cmdline}"
        exit 1
    fi

    timeout 30 auditctl -l >"${TEST_DIR}/rules.loaded" 2>"${TEST_DIR}/rules.err"
    list_rc=$?
    if [ "${list_rc}" -ne 0 ]; then
        LOG_ERROR "取不到已加载规则: auditctl -l rc=${list_rc} (期望 rc=0); stderr: $(tr '\n' ' ' <"${TEST_DIR}/rules.err" | head -c 300); cmdline: ${cmdline}"
    fi
    LOG_INFO "已加载规则 $(grep -c . "${TEST_DIR}/rules.loaded") 条; cmdline: ${cmdline}"$'\n'"$(head -n 25 "${TEST_DIR}/rules.loaded")"

    missing=""
    for syscall in ${KEY_SYSCALLS}; do
        if ! grep -qE "(^|[ ,])${syscall}([ ,]|\$)" "${TEST_DIR}/rules.loaded"; then
            missing="${missing} ${syscall}"
        fi
    done
    if [ -n "${missing}" ]; then
        LOG_ERROR "缺少关键 syscall 规则:${missing} (期望 ${KEY_SYSCALLS} 各至少一条已加载规则); cmdline: ${cmdline}; 已加载规则: $(head -n 10 "${TEST_DIR}/rules.loaded" | tr '\n' '|' | head -c 500)"
    fi

    [ -z "${missing}" ]
    result=$?
    CHECK_RESULT "${result}" 0 0 "object=关键 syscall 审计规则 expected execve/unlink/chmod 各至少 1 条已加载规则 actual 缺失:${missing:- <none>} (auditctl -l rc=${list_rc}); cmdline: ${cmdline}" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
