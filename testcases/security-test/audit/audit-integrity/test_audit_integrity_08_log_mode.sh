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
# @Desc      :   Security test: /var/log/audit/audit.log is mode 0600 owned by root:root, so audit records are not readable or writable by other users
# @TC        :   TC-SEC-AI-08
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=120

TEST_DIR="/tmp/sec_audit_integrity_08_log_mode"
AUDIT_LOG="/var/log/audit/audit.log"
EXPECTED_MODE="600"
EXPECTED_MODE_NUM=$((8#600))

# 审计日志本身也必须只给 root：可读 = 泄密（谁在什么时刻做了什么），
# 可写 = 篡改。判据取 stat 的实际 mode 与属主，不看 ls 的宽表格式。

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    cmdline=$(timeout 10 tr -d '\000' < /proc/cmdline 2>/dev/null)
    if [ ! -e "${AUDIT_LOG}" ]; then
        LOG_ERROR "前置缺失: ${AUDIT_LOG} 不存在 (期望 auditd 落盘到该路径, 实测不存在); ls -l /var/log/audit: $(ls -l /var/log/audit 2>&1 | tr '\n' ' ' | head -c 400); cmdline: ${cmdline}"
        exit 1
    fi

    meta=$(timeout 10 stat -c '%a %U %G' "${AUDIT_LOG}" 2>"${TEST_DIR}/stat.err")
    stat_rc=$?
    if [ "${stat_rc}" -ne 0 ]; then
        LOG_ERROR "前置校验失败: stat ${AUDIT_LOG} 失败 (期望 rc=0, 实测 rc=${stat_rc}): $(tr '\n' ' ' <"${TEST_DIR}/stat.err" | head -c 300)"
        exit 1
    fi
    mode=${meta%% *}
    rest=${meta#* }
    owner=${rest%% *}
    group=${rest#* }
    case "${mode}" in
        ''|*[!0-7]*) LOG_ERROR "unparsable mode '${mode}' object='${AUDIT_LOG}' mode='${mode}' stat_raw='${meta}'"; exit 1 ;;
    esac
    mode_num=$((8#${mode}))
    LOG_INFO "object=${AUDIT_LOG} mode=${mode} owner=${owner} group=${group}; ls -l: $(ls -l "${AUDIT_LOG}" 2>&1 | tr '\n' ' ' | head -c 200)"

    verdict=1
    if [ "${mode_num}" -ne "${EXPECTED_MODE_NUM}" ]; then
        verdict=0
        LOG_ERROR "审计日志权限不是 ${EXPECTED_MODE}: ${AUDIT_LOG} mode=${mode} (八进制比较 ${mode_num} != ${EXPECTED_MODE_NUM})"
    fi
    if [ "${owner}" != "root" ] || [ "${group}" != "root" ]; then
        verdict=0
        LOG_ERROR "审计日志属主不是 root:root: ${AUDIT_LOG} owner=${owner} group=${group}"
    fi

    [ "${verdict}" -eq 1 ]
    result=$?
    CHECK_RESULT "${result}" 0 0 "object=${AUDIT_LOG} expected mode ${EXPECTED_MODE} root:root actual mode=${mode} ${owner}:${group}; cmdline: ${cmdline}" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
