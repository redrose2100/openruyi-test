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
# @Desc      :   Security test: journald effective Seal/Storage/ForwardToSyslog values come from the merged config, and sealing + persistent storage are on
# @TC        :   TC-SEC-LT-03
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=90

TEST_DIR="/tmp/sec_log_tamper_03_journald_effective"

# 取的是**合并后**的生效配置（journald.conf + journald.conf.d/*.conf），
# 不是单个文件的文本：`systemd-analyze cat-config systemd/journald.conf` 输出的
# 就是 daemon 实际会读到的整份配置，同名指令后者覆盖前者，所以取最后一次出现；
# 打包默认值在该输出里是注释形式（`#Seal=yes`），同样按"最后一次出现"取值。
#
# 判定：Seal=yes（有 FSS 封条，篡改可被密码学发现）且 Storage ∈ {persistent, auto}
# （日志必须落盘，重启后仍可供取证）。ForwardToSyslog 只记录取值：是否同时转发
# 到 syslog 取决于站点策略，不作为失败条件。

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function effective_value() {
    local key=$1 value
    # 先取显式赋值（后出现的 drop-in 覆盖前一处），再退回打包默认值：
    # journald.conf 把默认值写成注释形式（`#Seal=yes`），cat-config 会原样带出来。
    # 注释行只在取值是单个字母词时才采信，避免把说明文字误当成取值。
    value=$(grep -E "^[[:space:]]*${key}[[:space:]]*=" "${TEST_DIR}/journald.merged" 2>/dev/null |
        tail -n 1 | cut -d= -f2- | tr -d '[:space:]')
    if [ -z "${value}" ]; then
        value=$(grep -E "^[[:space:]]*#[[:space:]]*${key}[[:space:]]*=[[:space:]]*[A-Za-z]+[[:space:]]*$" "${TEST_DIR}/journald.merged" 2>/dev/null |
            tail -n 1 | cut -d= -f2- | tr -d '[:space:]')
    fi
    printf '%s' "${value}"
}

function run_test() {
    LOG_INFO "Start to run test."

    if ! command -v systemd-analyze >/dev/null 2>&1; then
        LOG_ERROR "前置缺失: systemd-analyze 不存在 (期望 systemd 提供 systemd-analyze, 实测 command -v systemd-analyze 为空), 无法取 journald 合并生效值"
        exit 1
    fi

    timeout 60 systemd-analyze cat-config systemd/journald.conf >"${TEST_DIR}/journald.merged" 2>"${TEST_DIR}/cat-config.err"
    cat_rc=$?
    if [ "${cat_rc}" -ne 0 ]; then
        LOG_ERROR "前置校验失败: systemd-analyze cat-config systemd/journald.conf 未成功 (期望 rc=0, 实测 rc=${cat_rc}): $(tr '\n' ' ' <"${TEST_DIR}/cat-config.err" | head -c 400)"
        exit 1
    fi

    seal=$(effective_value Seal)
    storage=$(effective_value Storage)
    forward=$(effective_value ForwardToSyslog)
    # 显式配置与打包默认都取不到时（例如 cat-config 输出被裁剪），空值判红：
    # 本用例要求"能判定并记录取值"，取不到就不是通过。
    LOG_INFO "journald 生效值: Seal='${seal}' Storage='${storage}' ForwardToSyslog='${forward}'"
    LOG_INFO "journalctl --header 封条证据: $(timeout 30 journalctl --header 2>/dev/null | grep -iE 'seal|fss' | head -n 5 | tr '\n' '|')"
    LOG_INFO "合并配置相关行: $(grep -nE '^[[:space:]]*(Seal|Storage|ForwardToSyslog)[[:space:]]*=' "${TEST_DIR}/journald.merged" | tr '\n' '|' | head -c 500)"

    seal_ok=0
    case "${seal}" in
        yes | auto) seal_ok=1 ;;
    esac
    storage_ok=0
    case "${storage}" in
        persistent | auto) storage_ok=1 ;;
    esac

    printf 'Seal=%s (ok=%s) Storage=%s (ok=%s) ForwardToSyslog=%s\n' \
        "${seal:-<empty>}" "${seal_ok}" "${storage:-<empty>}" "${storage_ok}" "${forward:-<empty>}" >"${TEST_DIR}/verdict.txt"
    timeout 10 cat "${TEST_DIR}/verdict.txt"
    if [ "${seal_ok}" -ne 1 ] || [ "${storage_ok}" -ne 1 ]; then
        LOG_ERROR "journald 防篡改配置不足: Seal='${seal:-<empty>}' (要 yes/auto), Storage='${storage:-<empty>}' (要 persistent/auto); 合并配置: $(grep -E '^[[:space:]]*(Seal|Storage)=' "${TEST_DIR}/journald.merged" | tr '\n' '|' | head -c 400)"
    fi

    [ "${seal_ok}" -eq 1 ] && [ "${storage_ok}" -eq 1 ]
    result=$?
    CHECK_RESULT "${result}" 0 0 "object=systemd-analyze cat-config 的 journald 生效值 expected Seal∈{yes,auto} 且 Storage∈{persistent,auto} actual Seal='${seal:-<empty>}' Storage='${storage:-<empty>}' ForwardToSyslog='${forward:-<empty>}'" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
