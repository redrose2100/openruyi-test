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
# @Desc      :   Security test: kernel module signature enforcement is observable and forced (sig_enforce=Y, else dmesg/config evidence)
# @TC        :   TC-SEC-BC-02
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=90

TEST_DIR="/tmp/sec_boot_chain_02_module_sig_enforce"
SIG_ENFORCE_FILE="/sys/module/module/parameters/sig_enforce"

# 判定分三条可观测面，任一为"强制"才算通过：
#   1) /sys/module/module/parameters/sig_enforce 存在且为 Y/1（运行期生效值）；
#   2) 该文件不存在时退回 dmesg 的 "module verification" 记录；
#   3) 再看 /boot/config-$(uname -r) 的 CONFIG_MODULE_SIG_FORCE（仅作证据）。
# dmesg 被 dmesg_restrict 挡住 = 拿不到证据，不算通过（记 unreadable 判红）。

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    krel=$(uname -r)
    config_file="/boot/config-${krel}"
    printf '%s\n' "${krel}" >"${TEST_DIR}/krel.txt"
    if [ -r "${config_file}" ]; then
        timeout 10 grep -E '^CONFIG_MODULE_SIG(_FORCE)?=' "${config_file}" >"${TEST_DIR}/config.sig" 2>/dev/null
        LOG_INFO "内核配置证据 ${config_file}: $(tr '\n' ' ' <"${TEST_DIR}/config.sig")"
    else
        LOG_INFO "内核配置 ${config_file} 不可读, 仅作证据缺失记录"
    fi

    detail=""
    if [ -r "${SIG_ENFORCE_FILE}" ]; then
        raw_value=$(timeout 10 tr -d '\000\r\n' <"${SIG_ENFORCE_FILE}" 2>"${TEST_DIR}/sig.err")
        value=$(printf '%s' "${raw_value}" | tr '[:lower:]' '[:upper:]')
        case "${value}" in
            Y | 1) state="forced" ;;
            N | 0) state="not-forced" ;;
            *) state="unparsed" ;;
        esac
        detail="${SIG_ENFORCE_FILE}=${raw_value}"
    else
        state="no-sysfs"
        dmesg_out=$(timeout 20 dmesg 2>"${TEST_DIR}/dmesg.err")
        dmesg_rc=$?
        if [ "${dmesg_rc}" -ne 0 ] || [ -z "${dmesg_out}" ]; then
            state="unreadable"
            detail="${SIG_ENFORCE_FILE} 不存在且 dmesg 不可读 (rc=${dmesg_rc}, dmesg_restrict=$(cat /proc/sys/kernel/dmesg_restrict 2>/dev/null)); stderr='$(tr '\n' ' ' <"${TEST_DIR}/dmesg.err" | head -c 300)'"
        else
            sig_lines=$(printf '%s\n' "${dmesg_out}" | grep -i 'module verification' | head -n 5)
            detail="${SIG_ENFORCE_FILE} 不存在; dmesg 中 module verification 记录: $(printf '%s' "${sig_lines:-<none>}" | tr '\n' '|')"
            if [ -n "${sig_lines}" ]; then
                state="verification-failed-observed"
            else
                state="no-evidence"
            fi
        fi
    fi

    LOG_INFO "模块签名强制状态 state=${state} (${detail})"
    [ "${state}" = "forced" ]
    result=$?
    CHECK_RESULT "${result}" 0 0 "object=内核模块签名强制 expected sig_enforce=Y (或签名校验记录表明强制生效) actual state=${state}; 证据: ${detail}; 配置: $(tr '\n' ' ' <"${TEST_DIR}/config.sig" 2>/dev/null)" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
