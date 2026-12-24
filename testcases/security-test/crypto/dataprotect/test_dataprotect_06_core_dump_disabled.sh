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
# @Desc      :   Security test: core dumps are disabled (ulimit -c 0); the core_pattern handler is recorded as evidence
# @TC        :   TC-SEC-DP-06
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=120
TEST_DIR="/tmp/sec_dataprotect_06_core_dump"

# 判据：
#   A 当前进程的 `ulimit -c` 必须是 0（判红；不限长度 = 可能落盘整块内存镜像）；
#   B `/proc/sys/kernel/core_pattern` 只作证据，不判红：
#     以 `|` 开头 → evidence: core-dump-handler=systemd-coredump（handler 确实
#     是 systemd-coredump 时）/ core-dump-handler=pipe-<程序名>（其它管道 handler）；
#     否则       → evidence: core-dump-handler=kernel-<pattern>。
#   读不到 core_pattern 属"取不到"，仍判红，不落到第三种状态。

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    # 在子 shell 里取 ulimit，避免被调用方环境影响；-c 是 core 文件大小上限。
    core_limit=$(bash -c 'ulimit -c' 2>"${TEST_DIR}/ulimit.err" | tr -d '[:space:]')
    core_pattern=$(timeout 10 cat /proc/sys/kernel/core_pattern 2>"${TEST_DIR}/pattern.err" | head -n 1)
    suid_dumpable=$(timeout 10 cat /proc/sys/fs/suid_dumpable 2>/dev/null | tr -d '[:space:]')
    LOG_INFO "ulimit -c='${core_limit}'; core_pattern='${core_pattern}'; fs.suid_dumpable='${suid_dumpable}'"

    limit_ok=0
    case "${core_limit}" in
        '' )
            LOG_ERROR "取不到 ulimit -c: '${core_limit}' (期望整数或 unlimited, stderr: $(tr '\n' '|' <"${TEST_DIR}/ulimit.err" | head -c 300))"
            ;;
        unlimited | *[!0-9]*)
            LOG_ERROR "core dump 未关闭: ulimit -c='${core_limit}' (期望 0; unlimited = 不限大小, 整块内存镜像可能落盘); fs.suid_dumpable='${suid_dumpable}'"
            ;;
        0) limit_ok=1 ;;
        *)
            LOG_ERROR "core dump 未关闭: ulimit -c='${core_limit}' (期望 0); fs.suid_dumpable='${suid_dumpable}'"
            ;;
    esac

    pattern_ok=0
    case "${core_pattern}" in
        '|'*)
            pattern_ok=1
            # 只按 core_pattern 里的实际 handler 记账，不把任何管道 handler 都
            # 写成 systemd-coredump（abrt/apport 也是管道形态）。
            handler=${core_pattern#|}
            handler=${handler%% *}
            handler=${handler##*/}
            case "${handler}" in
                systemd-coredump) LOG_INFO "evidence: core-dump-handler=systemd-coredump" ;;
                '') LOG_INFO "evidence: core-dump-handler=pipe" ;;
                *) LOG_INFO "evidence: core-dump-handler=pipe-${handler}" ;;
            esac
            LOG_INFO "core_pattern 指向管道程序: '${core_pattern}'; /proc/sys/kernel/core_pipe_limit: $(timeout 10 cat /proc/sys/kernel/core_pipe_limit 2>&1 | tr '\n' '|')"
            ;;
        '')
            LOG_ERROR "取不到 core_pattern (期望 /proc/sys/kernel/core_pattern 非空, stderr: $(tr '\n' '|' <"${TEST_DIR}/pattern.err" | head -c 300))"
            ;;
        *)
            pattern_ok=1
            LOG_INFO "evidence: core-dump-handler=kernel-${core_pattern}"
            ;;
    esac

    [ "${limit_ok}" -eq 1 ] && [ "${pattern_ok}" -eq 1 ]
    result=$?
    CHECK_RESULT "${result}" 0 0 "object=core dump 关闭 expected ulimit -c=0 且 core_pattern 可读 actual ulimit -c='${core_limit}' core_pattern='${core_pattern}'" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
