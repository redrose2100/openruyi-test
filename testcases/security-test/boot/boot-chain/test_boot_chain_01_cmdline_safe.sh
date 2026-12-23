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
# @Desc      :   Security test: kernel cmdline carries none of the boot-chain weakening switches (nokaslr/selinux=0/init=/bin/sh/mitigations=off/iommu=off)
# @TC        :   TC-SEC-BC-01
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60

TEST_DIR="/tmp/sec_boot_chain_01_cmdline_safe"
CMDLINE_FILE="/proc/cmdline"

# 危险引导参数一律按"独立 token"匹配，避免 `iommu=offtoday` 这类误命中：
#   nokaslr            关 KASLR，内核基址固定
#   selinux=0          关强制访问控制
#   init=/bin/sh       跳过 init，直接进 root shell
#   mitigations=off    关全部 CPU 侧信道缓解
#   iommu=off          关 IOMMU，设备可 DMA 到任意内存
DANGEROUS_PATTERN='(^|[[:space:]])(nokaslr|selinux=0|init=/bin/sh|mitigations=off|iommu=off)([[:space:]]|$)'

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    if [ ! -r "${CMDLINE_FILE}" ]; then
        LOG_ERROR "前置校验失败: ${CMDLINE_FILE} 不可读 (期望可读并提供引导参数, 实测 -r 为假); ls -l: $(ls -l "${CMDLINE_FILE}" 2>&1 | tr '\n' ' ' | head -c 300)"
        exit 1
    fi

    cmdline=$(timeout 10 tr -d '\000' <"${CMDLINE_FILE}" 2>"${TEST_DIR}/read.err")
    read_rc=$?
    if [ "${read_rc}" -ne 0 ]; then
        LOG_ERROR "前置校验失败: 读取 ${CMDLINE_FILE} 失败 (期望 rc=0, 实测 rc=${read_rc}): $(tr '\n' ' ' <"${TEST_DIR}/read.err" | head -c 300)"
        exit 1
    fi
    printf '%s\n' "${cmdline}" >"${TEST_DIR}/cmdline.txt"

    # 正对照：真正从内核取到的 cmdline 一定带 root=/console=/BOOT_IMAGE= 之一。
    # 三者全无说明取到的不是本机引导参数（空串、被替换的文件），此时"没有危险项"
    # 不能当成通过，必须先判前置失败。
    if ! printf '%s\n' "${cmdline}" | grep -qE '(^|[[:space:]])(root=|console=|BOOT_IMAGE=)'; then
        LOG_ERROR "前置校验失败: ${CMDLINE_FILE} 内容不像本机引导参数 (期望含 root=/console=/BOOT_IMAGE= 之一, 实测 '${cmdline}')"
        exit 1
    fi

    hits=$(printf '%s\n' "${cmdline}" | grep -oE "${DANGEROUS_PATTERN}" | tr -s '[:space:]' ' ' | sed -e 's/^ //' -e 's/ $//' | sort -u | tr '\n' ',')
    hit_count=$(printf '%s\n' "${cmdline}" | grep -cE "${DANGEROUS_PATTERN}")
    LOG_INFO "object=/proc/cmdline 原文: ${cmdline}"
    LOG_INFO "命中危险项 ${hit_count} 项: ${hits:-<none>}"

    [ "${hit_count}" -eq 0 ]
    result=$?
    CHECK_RESULT "${result}" 0 0 "object=/proc/cmdline 危险引导参数 expected 0 项 (nokaslr|selinux=0|init=/bin/sh|mitigations=off|iommu=off) actual ${hit_count} 项 [${hits:-<none>}]; cmdline 原文: ${cmdline}" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
