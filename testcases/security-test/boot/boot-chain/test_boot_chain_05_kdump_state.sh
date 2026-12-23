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
# @Desc      :   Security test: kdump state is determinable, and an enabled kdump really has crash memory reserved
# @TC        :   TC-SEC-BC-05
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=90

TEST_DIR="/tmp/sec_boot_chain_05_kdump_state"
CRASH_SIZE_FILE="/sys/kernel/kexec_crash_size"

# 判定口径：
#   * 发行版声明了 kdump 但机器上既没有 kdump.service 也没有 kdumpctl → 前置缺失判红；
#   * 服务 disabled/static 且无 kdumpctl → 按"默认未启用"记录，不算红，但必须打印取值；
#   * 服务 enabled/active → /sys/kernel/kexec_crash_size 必须 > 0，否则是"声明启用
#     却没保留崩溃内存"的假配置，判红。

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function read_int() {
    value=$(timeout 10 tr -d '\000\r\n' <"$1" 2>/dev/null)
    case "${value}" in
        '' | *[!0-9]*) return 1 ;;
    esac
    printf '%s' "${value}"
}

function run_test() {
    LOG_INFO "Start to run test."

    unit_present=0
    service_state="no-systemctl"
    if command -v systemctl >/dev/null 2>&1; then
        timeout 20 systemctl list-unit-files kdump.service >"${TEST_DIR}/unit-files.txt" 2>"${TEST_DIR}/unit-files.err"
        grep -qE '^kdump\.service' "${TEST_DIR}/unit-files.txt" && unit_present=1
        service_state=$(timeout 30 systemctl is-enabled kdump 2>/dev/null)
        active_state=$(timeout 30 systemctl is-active kdump 2>/dev/null)
    else
        active_state="no-systemctl"
    fi
    kdumpctl_state="absent"
    if command -v kdumpctl >/dev/null 2>&1; then
        kdumpctl_state=$(timeout 30 kdumpctl status 2>&1 | tr '\n' ' ' | head -c 300)
    fi

    if [ "${unit_present}" -eq 0 ] && [ "${kdumpctl_state}" = "absent" ]; then
        LOG_ERROR "前置缺失: 既无 kdump.service 单元也无 kdumpctl (期望发行版提供 kdump 能力, 实测单元清单无 kdump.service: $(tr '\n' ' ' <"${TEST_DIR}/unit-files.txt" | head -c 200), command -v kdumpctl 为空)"
        exit 1
    fi

    crash_size="unreadable"
    if read_int "${CRASH_SIZE_FILE}" >/dev/null 2>&1; then
        crash_size=$(read_int "${CRASH_SIZE_FILE}")
    fi
    LOG_INFO "kdump 取值: unit_present=${unit_present} is-enabled='${service_state:-<empty>}' is-active='${active_state:-<empty>}' kexec_crash_size=${crash_size} kdumpctl='${kdumpctl_state}'"

    verdict=1
    if [ "${service_state}" = "enabled" ] || [ "${service_state}" = "enabled-runtime" ] || [ "${active_state}" = "active" ]; then
        if [ "${crash_size}" = "unreadable" ]; then
            LOG_ERROR "kdump 声明为启用 (is-enabled='${service_state}', is-active='${active_state}') 但 ${CRASH_SIZE_FILE} 不可读/非整数: $(cat "${CRASH_SIZE_FILE}" 2>&1 | tr '\n' ' ' | head -c 200)"
            verdict=0
        elif [ "${crash_size}" -le 0 ]; then
            LOG_ERROR "kdump 声明为启用但未保留崩溃内存: ${CRASH_SIZE_FILE}=${crash_size}"
            verdict=0
        fi
    else
        # 默认未启用不算红：这是发行版的默认取值，用例要求的是"可判定且取值被记录"。
        LOG_INFO "kdump 未启用 (is-enabled='${service_state:-<empty>}'), 按发行版默认处理: 不算红, 取值已记录"
    fi

    [ "${verdict}" -eq 1 ]
    result=$?
    CHECK_RESULT "${result}" 0 0 "object=kdump 状态与崩溃内存 expected 未启用时如实记录取值 (disabled 不算红), 声明启用时 kexec_crash_size>0 actual is-enabled='${service_state:-<empty>}' is-active='${active_state:-<empty>}' kexec_crash_size=${crash_size} kdumpctl='${kdumpctl_state}'" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
