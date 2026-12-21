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

    sshd -t >"${TEST_DIR}/sshd.out" 2>"${TEST_DIR}/sshd.err"
    sshd_rc=$?
    sshd -T >"${TEST_DIR}/effective.txt" 2>>"${TEST_DIR}/sshd.err"
    effective_rc=$?
    effective=$(grep -cE '^(port|permitrootlogin|passwordauthentication) ' "${TEST_DIR}/effective.txt")

    LOG_INFO "diag: effective.txt bytes=$(wc -c <"${TEST_DIR}/effective.txt" 2>/dev/null || echo NA)"
    LOG_INFO "diag: effective.txt head3=$(head -3 "${TEST_DIR}/effective.txt" 2>/dev/null | tr '\n' '|')"
    LOG_INFO "diag: sshd -V: $(sshd -V 2>&1 | head -2 | tr '\n' '|')"
    LOG_INFO "diag: sshd path=$(readlink -f "$(command -v sshd)" 2>/dev/null || echo NA)"
    LOG_INFO "diag: pkgs=$(rpm -q openssh openssh-server 2>&1 | tr '\n' ' ')"

    test "${sshd_rc}" -eq 0 && test "${effective_rc}" -eq 0 && test "${effective}" -ge 2 && test -r /etc/ssh/sshd_config
    CHECK_RESULT $? 0 0 "sshd -t 应无语法错误且 sshd -T 能导出配置项, 实际: config_rc=${sshd_rc} effective_items=${effective} effective_rc=${effective_rc} stderr='$(cat "${TEST_DIR}/sshd.err")'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    # 本机无法复现，删除 TEST_DIR 前把关键证据打进本轮日志（取 LOG_INFO 而非另建目录）。
    LOG_INFO "diag: effective.txt head20: $(head -20 "${TEST_DIR}/effective.txt" 2>&1 | tr '\n' '|')"
    LOG_INFO "diag: sshd.err head20: $(head -20 "${TEST_DIR}/sshd.err" 2>&1 | tr '\n' '|')"
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
