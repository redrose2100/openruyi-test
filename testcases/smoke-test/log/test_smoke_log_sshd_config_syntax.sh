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
# @Date      :   2026-12-18
# @License   :   Mulan PSL v2
# @Desc      :   Smoke test: the shipped sshd configuration passes a syntax check
# @TC        :   TC-SMOKE-LOG-03
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_log_sshd_config_syntax"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    # sshd -T 读不到主机密钥会直接失败，镜像里没跑过 sshd-keygen 时先生成。
    # 生成失败不判红，只留痕；结果仍由 sshd -T 的退出码与 stderr 决定。
    ssh-keygen -A >"${TEST_DIR}/keygen.out" 2>"${TEST_DIR}/keygen.err"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    sshd -t >"${TEST_DIR}/sshd_t.out" 2>"${TEST_DIR}/sshd_t.err"
    sshd_t_rc=$?
    sshd -T >"${TEST_DIR}/effective.txt" 2>"${TEST_DIR}/effective.err"
    sshd_T_rc=$?
    effective_lines=$(wc -l <"${TEST_DIR}/effective.txt")
    sshd -T 2>/dev/null | wc -l >"${TEST_DIR}/effective_wc.txt"
    effective_wc=$(cat "${TEST_DIR}/effective_wc.txt")
    { sshd -T 2>&1 >/dev/null; } >"${TEST_DIR}/effective_stderr_only.txt"

    LOG_INFO "diag: sshd -t rc=${sshd_t_rc} stderr=$(tr '\n' '|' <"${TEST_DIR}/sshd_t.err")"
    LOG_INFO "diag: sshd -T rc=${sshd_T_rc} stdout_lines=${effective_lines} wc_lines=${effective_wc}"
    LOG_INFO "diag: sshd -T stderr=$(tr '\n' '|' <"${TEST_DIR}/effective.err")"
    LOG_INFO "diag: sshd -T 2>&1 >/dev/null stderr=$(tr '\n' '|' <"${TEST_DIR}/effective_stderr_only.txt")"
    LOG_INFO "diag: effective.txt bytes=$(wc -c <"${TEST_DIR}/effective.txt" 2>/dev/null || echo NA)"
    LOG_INFO "diag: effective.txt head3=$(head -3 "${TEST_DIR}/effective.txt" 2>/dev/null | tr '\n' '|')"
    LOG_INFO "diag: sshd -V: $(sshd -V 2>&1 | head -2 | tr '\n' '|')"
    LOG_INFO "diag: sshd path=$(readlink -f "$(command -v sshd)" 2>/dev/null || echo NA)"
    LOG_INFO "diag: pkgs=$(rpm -q openssh openssh-server 2>&1 | tr '\n' ' ')"

    test "${sshd_t_rc}" -eq 0 && test "${sshd_T_rc}" -eq 0 && test "${effective_lines}" -gt 0
    CHECK_RESULT $? 0 0 "sshd -t 应无语法错误且 sshd -T 应导出配置项, 实际: t_rc=${sshd_t_rc} T_rc=${sshd_T_rc} T_lines=${effective_lines} wc_lines=${effective_wc} t_stderr='$(cat "${TEST_DIR}/sshd_t.err")' T_stderr='$(cat "${TEST_DIR}/effective.err")' route_stderr='$(cat "${TEST_DIR}/effective_stderr_only.txt")'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    # 本机无法复现，删除 TEST_DIR 前把关键证据打进本轮日志（取 LOG_INFO 而非另建目录）。
    LOG_INFO "diag: effective.txt head20: $(head -20 "${TEST_DIR}/effective.txt" 2>&1 | tr '\n' '|')"
    LOG_INFO "diag: sshd -t stderr head20: $(head -20 "${TEST_DIR}/sshd_t.err" 2>&1 | tr '\n' '|')"
    LOG_INFO "diag: sshd -T stderr head20: $(head -20 "${TEST_DIR}/effective.err" 2>&1 | tr '\n' '|')"
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
