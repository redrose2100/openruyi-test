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
# @Date      :   2026-12-21
# @License   :   Mulan PSL v2
# @Desc      :   Security test: sshd effective KEX list has no SHA1 or group1 diffie-hellman entry
# @TC        :   TC-SEC-AR-07
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=120
TEST_DIR="/tmp/security_auth_remote_07_kexalgorithms"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"

    if ! timeout 30 rpm -q openssh-server >/dev/null 2>&1 && ! timeout 30 rpm -q --whatprovides openssh-server >/dev/null 2>&1; then
        LOG_ERROR "前置校验失败: 镜像未装 openssh-server (期望 rpm -q openssh-server 成功, 实测: $(timeout 30 rpm -q openssh-server 2>&1 | tr '\n' ' '))"
        exit 1
    fi
    if ! command -v sshd >/dev/null 2>&1; then
        LOG_ERROR "前置校验失败: sshd 命令不存在 (期望 openssh-server 提供 sshd, 实测 command -v sshd 为空)"
        exit 1
    fi

    timeout 30 sshd -T >"${TEST_DIR}/sshd-T.out" 2>"${TEST_DIR}/sshd-T.err"
    sshd_rc=$?
    if [ "${sshd_rc}" -ne 0 ]; then
        LOG_ERROR "前置校验失败: sshd -T 应成功输出生效配置 (期望 rc=0, 实测 rc=${sshd_rc}) stderr='$(tr '\n' ' ' <"${TEST_DIR}/sshd-T.err" | head -c 500)'"
        exit 1
    fi
    LOG_INFO "sshd -T 生效配置 $(wc -l <"${TEST_DIR}/sshd-T.out") 行"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    # 镜像上 sshd -T 的键是规范大小写（KexAlgorithms），键按大小写不敏感比较。
    actual=$(awk 'tolower($1) == "kexalgorithms" { print $2; exit }' "${TEST_DIR}/sshd-T.out")
    LOG_INFO "sshd -T kexalgorithms: '${actual}'"
    weak=$(printf '%s' "${actual}" | tr ',' '\n' | grep -iE 'sha1|diffie-hellman-group1' | paste -sd, -)
    test -n "${actual}" && test -z "${weak}"
    CHECK_RESULT $? 0 0 "sshd 生效配置 kexalgorithms 期望不含 sha1/diffie-hellman-group1, 实测命中 '${weak}', 全量 '${actual}'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
