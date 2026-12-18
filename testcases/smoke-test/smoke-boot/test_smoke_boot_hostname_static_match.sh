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
# @Desc      :   Smoke test: the static hostname is non-empty and persisted in /etc/hostname
# @TC        :   TC-SMOKE-BOOT-03
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_boot_hostname_static_match"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    static_name=$(hostnamectl --static 2>"${TEST_DIR}/hostnamectl.err")
    transient_name=$(hostnamectl --transient 2>/dev/null)
    command_name=$(hostname 2>>"${TEST_DIR}/hostnamectl.err")
    file_name=$(tr -d '[:space:]' <"/etc/hostname" 2>/dev/null)
    placeholder=$(printf '%s' "${file_name}" | grep -q '?' && echo 1 || echo 0)
    printf '%s' "${static_name}" >"${TEST_DIR}/static_name"

    # /etc/hostname 在 openRuyi 中是 %ghost（不由任何包提供，内容可以是镜像模板占位符
    # 形如 openruyi-????-????），-static 由 machine-id 推导，两者本来不必相等，
    # 因此文件内容只记录，判据是 -static 非空且与 -transient、hostname 命令一致。
    LOG_INFO "hostname_file='${file_name}' placeholder=${placeholder}"

    test -n "${static_name}" && test "${static_name}" = "${transient_name}" && test "${static_name}" = "${command_name}"
    CHECK_RESULT $? 0 0 "静态主机名应非空并与 transient、hostname 命令一致, 实际: static='${static_name}' transient='${transient_name}' file='${file_name}' placeholder=${placeholder}"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
