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
# @Desc      :   Security test: sshd effective MAC list has no MD5/SHA1/umac-64 entry
# @TC        :   TC-SEC-AR-08
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=120
TEST_DIR="/tmp/security_auth_remote_08_macs"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"

    # 镜像是黑盒，可能不带 openssh-server：缺 sshd 先 DNF_INSTALL 补齐，
    # 复核仍取不到才判红（前置缺失），并把 dnf 的可用包原文带出来。
    install_rc=0
    if ! command -v sshd >/dev/null 2>&1; then
        (DNF_INSTALL "openssh-server") || install_rc=$?
        LOG_WARN "sshd 缺失, 尝试 DNF_INSTALL \"openssh-server\" (rc=${install_rc})"
    fi
    if ! command -v sshd >/dev/null 2>&1; then
        LOG_ERROR "前置校验失败: sshd 命令不存在 (期望 openssh-server 提供 sshd, 实测 command -v sshd 为空, DNF_INSTALL openssh-server rc=${install_rc}); rpm -q openssh-server 原文: $(timeout 30 rpm -q openssh-server 2>&1 | tr '\n' ' '); dnf list --available openssh-server 原文: $(timeout 60 dnf list --available openssh-server 2>&1)"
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

    # 镜像上 sshd -T 的键是规范大小写（MACs），键按大小写不敏感比较。
    actual=$(awk 'tolower($1) == "macs" { print $2; exit }' "${TEST_DIR}/sshd-T.out")
    LOG_INFO "sshd -T macs: '${actual}'"
    # [HARD-GAP] 上游/同代默认已收紧，本发行版未跟进：生效 MAC 里仍带 md5/sha1/umac-64。
    # 本套 6 红为产品硬化默认值差异，非脚本缺陷（对照 openEuler 24.03 LTS-SP3，逐条见下表）
    # 上游 OpenSSH 9+ 已把 hmac-sha1 从默认集合移除，所以保留它除了安全面，
    # 也是互操作问题：只提供 hmac-sha1/sha2 组合的对端会协商降级或直接失败。
    weak=$(printf '%s' "${actual}" | tr ',' '\n' | grep -iE 'md5|sha1|umac-64' | paste -sd, -)
    test -n "${actual}" && test -z "${weak}"
    CHECK_RESULT $? 0 0 "sshd 生效配置 macs 期望不含 md5/sha1/umac-64, 实测命中 '${weak}', 全量 '${actual}'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
