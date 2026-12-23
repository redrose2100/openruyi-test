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
# @Desc      :   Smoke test: the OpenSSH client reports an OpenSSH version
# @TC        :   TC-SMOKE-RUNTIME-08
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=300
TEST_DIR="/tmp/smoke_runtime_ssh_client"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    DNF_INSTALL "openssh-clients"
    command -v ssh || { LOG_ERROR "openssh-clients 安装了但 /usr/bin/ssh 不存在"; exit 1; }
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    ssh -V >"${TEST_DIR}/version.out" 2>"${TEST_DIR}/version.err"
    ssh_rc=$?
    version_line=$(head -n 1 "${TEST_DIR}/version.err")
    ssh_binary=$(command -v ssh 2>/dev/null)
    version=$(printf '%s\n' "${version_line}" | grep -oE 'OpenSSH_[0-9]+\.[0-9]+[A-Za-z0-9.]*')

    test "${ssh_rc}" -eq 0 && test -n "${ssh_binary}" && test -n "${version}" && printf '%s\n' "${version_line}" | grep -q 'OpenSSH'
    CHECK_RESULT $? 0 0 "ssh -V 应报告 OpenSSH 版本, 实际: rc=${ssh_rc} binary='${ssh_binary}' version='${version}' line='${version_line}'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
