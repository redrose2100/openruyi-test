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
# @Desc      :   Security test: /etc/sudoers is mode 0440 owned by root:root
# @TC        :   TC-SEC-APR-02
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=120
TEST_DIR="/tmp/security_auth_privilege_02_sudoers_mode"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    if [ "$(timeout 10 id -u)" -ne 0 ]; then
        LOG_ERROR "前置校验失败: 需要 root 读 sudoers 属性 (期望 uid=0, 实测 uid=$(timeout 10 id -u))"
        exit 1
    fi
    if [ ! -f /etc/sudoers ]; then
        ( DNF_INSTALL "sudo" )
        install_rc=$?
        if [ ! -f /etc/sudoers ]; then
            LOG_ERROR "前置校验失败: /etc/sudoers 不存在且装 sudo 后仍未生成 (DNF_INSTALL rc=${install_rc}; dnf list --available sudo 原文: $(timeout 90 dnf list --available sudo 2>&1 | timeout 10 head -n 5 | timeout 10 tr '\n' ' '))"
            exit 1
        fi
        touch "${TEST_DIR}/sudo_installed"
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    # 生效值取 stat：0400 组读也会让非 root 用户读到策略内容，0440 是 sudo 的出厂值。
    mode=$(timeout 20 stat -c '%a' /etc/sudoers 2>&1)
    owner=$(timeout 20 stat -c '%U:%G' /etc/sudoers 2>&1)
    LOG_INFO "/etc/sudoers mode='${mode}' owner='${owner}'"

    verdict=0
    [ "${mode}" = "440" ] || verdict=1
    [ "${owner}" = "root:root" ] || verdict=1

    test "${verdict}" -eq 0
    CHECK_RESULT $? 0 0 "object=/etc/sudoers 权限与属主 expected mode=440 owner=root:root actual mode='${mode}' owner='${owner}'"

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
