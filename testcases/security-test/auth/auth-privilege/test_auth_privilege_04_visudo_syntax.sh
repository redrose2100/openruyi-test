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
# @Desc      :   Security test: the whole sudo policy parses cleanly (visudo -c -q)
# @TC        :   TC-SEC-APR-04
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=120
TEST_DIR="/tmp/security_auth_privilege_04_visudo_syntax"

# 判据：visudo -c -q 解析 /etc/sudoers 及其 include 的 sudoers.d，rc 必须为 0。
# 解析失败时 sudo 会整体拒绝工作（deny all），也可能是"多了一条放行规则但语法错"，
# 两种情况都不能算收敛，统一判红；失败消息带 visudo 原文便于定位到行。
function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    if [ "$(timeout 10 id -u)" -ne 0 ]; then
        LOG_ERROR "前置校验失败: 需要 root 运行 visudo (期望 uid=0, 实测 uid=$(timeout 10 id -u))"
        exit 1
    fi
    if ! command -v visudo >/dev/null 2>&1; then
        ( DNF_INSTALL "sudo" )
        install_rc=$?
        if ! command -v visudo >/dev/null 2>&1; then
            LOG_ERROR "前置校验失败: visudo 缺失且装 sudo 后仍不可用 (DNF_INSTALL rc=${install_rc}; dnf list --available sudo 原文: $(timeout 90 dnf list --available sudo 2>&1 | timeout 10 head -n 5 | timeout 10 tr '\n' ' '))"
            exit 1
        fi
        touch "${TEST_DIR}/sudo_installed"
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    timeout 60 visudo -c -q >"${TEST_DIR}/visudo.out" 2>&1
    visudo_rc=$?
    LOG_INFO "visudo -c -q rc=${visudo_rc} 输出='$(timeout 10 tr '\n' '|' <"${TEST_DIR}/visudo.out" | timeout 10 head -c 500)'"

    test "${visudo_rc}" -eq 0
    CHECK_RESULT $? 0 0 "object=sudo 策略语法(expected visudo -c -q rc=0) actual rc=${visudo_rc} 输出='$(timeout 10 tr '\n' '|' <"${TEST_DIR}/visudo.out" | timeout 10 head -c 500)'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    if [ -f "${TEST_DIR}/sudo_installed" ]; then
        DNF_REMOVE
    fi
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
