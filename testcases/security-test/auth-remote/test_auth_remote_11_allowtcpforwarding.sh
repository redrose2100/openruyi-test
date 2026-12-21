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
# @Desc      :   Security test: sshd effective config disables TCP forwarding (no, restricted accepted)
# @TC        :   TC-SEC-AR-11
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=120
TEST_DIR="/tmp/security_auth_remote_11_allowtcpforwarding"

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

    # 镜像上 sshd -T 的键是规范大小写（AllowTcpForwarding），键与值都按大小写不敏感比较。
    # 日志仍打印来自 sshd -T 的原始值，不做大小写归一。
    # [HARD-GAP] 上游/同代默认已收紧，本发行版未跟进：生效值仍是 yes（放行 TCP 转发）。
    # 本套 6 红为产品硬化默认值差异，非脚本缺陷（对照 openEuler 24.03 LTS-SP3，逐条见下表）
    actual=$(awk 'tolower($1) == "allowtcpforwarding" { print $2; exit }' "${TEST_DIR}/sshd-T.out")
    LOG_INFO "sshd -T allowtcpforwarding: '${actual}'"
    case "${actual,,}" in
        no | restricted) result=0 ;;
        *) result=1 ;;
    esac
    CHECK_RESULT ${result} 0 0 "sshd 生效配置 allowtcpforwarding 期望 'no' 或 'restricted', 实测 '${actual}'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
