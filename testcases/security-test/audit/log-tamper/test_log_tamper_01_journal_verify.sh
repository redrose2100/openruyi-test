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
# @Desc      :   Security test: journalctl --verify passes for every on-disk journal file (no FAIL line, at least one PASS)
# @TC        :   TC-SEC-LT-01
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=180

TEST_DIR="/tmp/sec_log_tamper_01_journal_verify"

# `journalctl --verify` 逐文件校验 journal 结构（有 FSS 封条时含 HMAC）：
#   * 退出码必须为 0；
#   * 输出里不能有 FAIL 行；
#   * 必须至少有一行 PASS —— 防"没有任何 journal 文件、命令空转"被当成通过。

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    if ! command -v journalctl >/dev/null 2>&1; then
        LOG_ERROR "前置缺失: journalctl 不存在 (期望 systemd 提供 journalctl, 实测 command -v journalctl 为空); rpm -q --whatprovides /bin/journalctl: $(timeout 30 rpm -q --whatprovides /bin/journalctl 2>&1 | tr '\n' ' ' | head -c 200)"
        exit 1
    fi

    journal_files=$(find /var/log/journal /run/log/journal -type f -name '*.journal' 2>/dev/null | wc -l)
    LOG_INFO "journal 文件数 (/var/log/journal + /run/log/journal): ${journal_files}"
    if [ "${journal_files}" -eq 0 ]; then
        LOG_ERROR "前置缺失: 机器上没有任何 journal 文件 (期望 /var/log/journal 或 /run/log/journal 下存在 *.journal, 实测 0 个); journalctl --header: $(timeout 30 journalctl --header 2>&1 | tr '\n' ' ' | head -c 400)"
        exit 1
    fi

    timeout 150 journalctl --verify >"${TEST_DIR}/verify.out" 2>&1
    verify_rc=$?
    pass_count=$(grep -c '^PASS' "${TEST_DIR}/verify.out")
    fail_count=$(grep -c '^FAIL' "${TEST_DIR}/verify.out")
    LOG_INFO "journalctl --verify rc=${verify_rc} PASS=${pass_count} FAIL=${fail_count} (共检查 ${journal_files} 个文件)"$'\n'"$(head -n 40 "${TEST_DIR}/verify.out")"

    if [ "${verify_rc}" -ne 0 ] || [ "${fail_count}" -ne 0 ] || [ "${pass_count}" -eq 0 ]; then
        LOG_ERROR "journal 校验未全通过: rc=${verify_rc} PASS=${pass_count} FAIL=${fail_count}; 失败行: $(grep -E '^FAIL' "${TEST_DIR}/verify.out" | head -n 10 | tr '\n' '|')"
    fi
    [ "${verify_rc}" -eq 0 ] && [ "${fail_count}" -eq 0 ] && [ "${pass_count}" -ge 1 ]
    result=$?
    CHECK_RESULT "${result}" 0 0 "object=journalctl --verify expected rc=0 且无 FAIL 且 PASS>=1 actual rc=${verify_rc} PASS=${pass_count} FAIL=${fail_count}; 首个失败行: $(grep -E '^FAIL' "${TEST_DIR}/verify.out" | head -n 1 | head -c 300)" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
