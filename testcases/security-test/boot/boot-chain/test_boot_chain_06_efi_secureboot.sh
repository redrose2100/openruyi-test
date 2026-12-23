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
# @Desc      :   Security test: probe EFI and Secure Boot state; riscv64 KVM without EFI firmware skips with skip_reason=no-uefi
# @TC        :   TC-SEC-BC-06
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=180

TEST_DIR="/tmp/sec_boot_chain_06_efi_secureboot"
MOKUTIL_BIN="mokutil"

# 探测顺序：
#   1) /sys/firmware/efi 不存在 = 不是 EFI 引导。riscv64 虚拟化通常没有 OVMF/EFI
#      变量，该环境下本项不可能具备，按 skip_reason=no-uefi + exit 255 跳过（不判红）。
#   2) 有 EFI 则必须有 mokutil（缺了先装），且 `mokutil --sb-state` 报告
#      "SecureBoot enabled"。EFI 引导但 Secure Boot 关闭 = 启动链可被替换内核，
#      判红，并把 efivars 与 sb-state 原文留证。

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    arch=$(uname -m)
    if [ ! -d /sys/firmware/efi ]; then
        LOG_WARN "skip_reason=no-uefi /sys/firmware/efi 不存在 (arch=${arch}, 无 EFI 变量, 该环境下 Secure Boot 不可能具备)"
        printf 'skip_reason=%s\n' "no-uefi"
        exit 255
    fi

    efi_entries=$(ls -1 /sys/firmware/efi 2>/dev/null | tr '\n' ' ')
    LOG_INFO "EFI 目录存在 (arch=${arch}): ${efi_entries}"

    if ! command -v "${MOKUTIL_BIN}" >/dev/null 2>&1; then
        install_rc=0
        (DNF_INSTALL "mokutil") || install_rc=$?
        LOG_INFO "DNF_INSTALL mokutil rc=${install_rc}"
    fi
    if ! command -v "${MOKUTIL_BIN}" >/dev/null 2>&1; then
        available=$(timeout 60 dnf list --available mokutil 2>&1 | tr '\n' ' ' | head -c 600)
        LOG_ERROR "前置缺失: EFI 引导下缺少 mokutil, 无法判定 Secure Boot 状态 (期望 DNF_INSTALL mokutil 后 command -v mokutil 有输出, 实测为空); dnf list --available mokutil 原文: ${available}"
        exit 1
    fi

    timeout 30 "${MOKUTIL_BIN}" --sb-state >"${TEST_DIR}/sb.out" 2>"${TEST_DIR}/sb.err"
    sb_rc=$?
    sb_state=$(tr '\n' ' ' <"${TEST_DIR}/sb.out")
    LOG_INFO "mokutil --sb-state (rc=${sb_rc}): ${sb_state} stderr='$(tr '\n' ' ' <"${TEST_DIR}/sb.err" | head -c 300)'"

    printf '%s\n' "${sb_state}" | grep -qi 'SecureBoot enabled'
    result=$?
    if [ "${result}" -ne 0 ]; then
        LOG_ERROR "Secure Boot 未启用: efivars=$(ls -1 /sys/firmware/efi/efivars 2>/dev/null | wc -l) 项, sb-state 原文='${sb_state}'"
    fi
    CHECK_RESULT "${result}" 0 0 "object=EFI Secure Boot expected mokutil --sb-state 含 'SecureBoot enabled' actual '${sb_state}' (rc=${sb_rc}); efivars: $(ls -1 /sys/firmware/efi/efivars 2>/dev/null | wc -l) 项" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
