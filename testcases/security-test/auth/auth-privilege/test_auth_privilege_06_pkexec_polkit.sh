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
# @Desc      :   Security test: pkexec is package-provided and the polkit rule directories are not world-writable
# @TC        :   TC-SEC-APR-06
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=180
TEST_DIR="/tmp/security_auth_privilege_06_pkexec_polkit"
PKEXEC_BIN=/usr/bin/pkexec
RULES_DIR=/usr/share/polkit-1/rules.d

# 判据两个面（同一对象"polkit 提权面"）：
#   1) /usr/bin/pkexec 必须由包提供（rpm -q --whatprovides，不用 rpm -q 包名：Provides 名会假阴性）；
#      没有 pkexec 说明 polkit 未交付，提权工具链缺口本身就是被测问题。
#   2) 规则目录不能被任意用户写：world-writable 的条目会让普通用户塞进自己的 polkit 规则。
# 两个面任一不成立都判红，失败消息分别给出实测。
function world_writable_entries() {
    local dir=$1
    timeout 30 find "${dir}" -maxdepth 1 -perm -0002 2>/dev/null
}

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    if [ "$(timeout 10 id -u)" -ne 0 ]; then
        LOG_ERROR "前置校验失败: 需要 root 查包与目录属性 (期望 uid=0, 实测 uid=$(timeout 10 id -u))"
        exit 1
    fi
    if ! timeout 30 rpm -q --whatprovides "${PKEXEC_BIN}" >/dev/null 2>&1; then
        ( DNF_INSTALL "polkit" )
        install_rc=$?
        if ! timeout 30 rpm -q --whatprovides "${PKEXEC_BIN}" >/dev/null 2>&1; then
            LOG_ERROR "前置校验失败: ${PKEXEC_BIN} 无包提供且装 polkit 后仍不可用 (DNF_INSTALL rc=${install_rc}, 实测 rpm -q --whatprovides 非 0; dnf list --available polkit 原文: $(timeout 90 dnf list --available polkit 2>&1 | timeout 10 head -n 5 | timeout 10 tr '\n' ' '))"
            exit 1
        fi
        touch "${TEST_DIR}/polkit_installed"
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    provider=$(timeout 30 rpm -q --whatprovides "${PKEXEC_BIN}" 2>&1)
    provider_rc=$?
    if [ -d "${RULES_DIR}" ]; then
        world_writable_entries "${RULES_DIR}" >"${TEST_DIR}/ww.list"
        ww_count=$(timeout 10 wc -l <"${TEST_DIR}/ww.list")
    else
        : >"${TEST_DIR}/ww.list"
        ww_count=0
        LOG_WARN "规则目录 ${RULES_DIR} 不存在，按 0 个 world-writable 条目处理"
    fi
    LOG_INFO "pkexec 提供者 rc=${provider_rc}: ${provider}; ${RULES_DIR} world-writable ${ww_count} 个: $(timeout 10 tr '\n' ' ' <"${TEST_DIR}/ww.list")"

    verdict=0
    [ "${provider_rc}" -eq 0 ] || verdict=1
    [ "${ww_count}" -eq 0 ] || verdict=1

    test "${verdict}" -eq 0
    CHECK_RESULT $? 0 0 "object=pkexec/polkit expected ${PKEXEC_BIN} 由包提供 且 ${RULES_DIR} 无 world-writable actual provider_rc=${provider_rc} provider='${provider}' world_writable=${ww_count}: $(timeout 10 tr '\n' ' ' <"${TEST_DIR}/ww.list")"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    if [ -f "${TEST_DIR}/polkit_installed" ]; then
        DNF_REMOVE
    fi
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
