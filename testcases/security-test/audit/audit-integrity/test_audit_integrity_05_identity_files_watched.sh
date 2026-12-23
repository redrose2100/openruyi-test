#!/usr/bin/bash

# Copyright (c) 2026. openRuyi contributors. ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY, OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.

# #############################################
# @Author    :   openruyi-autotest
# @Contact   :   openruyi@osssc.ac.cn
# @Date      :   2026-12-23
# @License   :   Mulan PSL v2
# @Desc      :   Security test: /etc/passwd, /etc/shadow and /etc/sudoers are watched by loaded audit rules (-w or -F path=)
# @TC        :   TC-SEC-AI-05
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=180

TEST_DIR="/tmp/sec_audit_integrity_05_identity_files_watched"

# 身份与授权文件被改动是提权的第一步，必须留下审计记录。判据取内核已加载规则
# （auditctl -l）里出现的路径——`-w /etc/passwd` 与 `-F path=/etc/passwd` 都会
# 让路径以字面量出现，两者都算命中；不读 rules.d 文本。

TARGET_FILES="/etc/passwd /etc/shadow /etc/sudoers"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    cmdline=$(timeout 10 tr -d '\000' < /proc/cmdline 2>/dev/null)
    if ! command -v auditctl >/dev/null 2>&1; then
        install_rc=0
        (DNF_INSTALL "audit") || install_rc=$?
        LOG_INFO "DNF_INSTALL audit rc=${install_rc}"
    fi
    if ! command -v auditctl >/dev/null 2>&1; then
        available=$(timeout 60 dnf list --available audit 2>&1 | tr '\n' ' ' | head -c 600)
        LOG_ERROR "前置缺失: auditctl 不可用 (期望 DNF_INSTALL audit 后 command -v auditctl 有输出, 实测为空); dnf list --available audit 原文: ${available}; cmdline: ${cmdline}"
        exit 1
    fi

    timeout 30 auditctl -l >"${TEST_DIR}/rules.loaded" 2>"${TEST_DIR}/rules.err"
    list_rc=$?
    if [ "${list_rc}" -ne 0 ]; then
        LOG_ERROR "取不到已加载规则: auditctl -l rc=${list_rc} (期望 rc=0); stderr: $(tr '\n' ' ' <"${TEST_DIR}/rules.err" | head -c 300); cmdline: ${cmdline}"
    fi
    LOG_INFO "已加载规则 $(grep -c . "${TEST_DIR}/rules.loaded") 条; cmdline: ${cmdline}"

    missing=""
    watched=""
    for path in ${TARGET_FILES}; do
        if grep -qF -- "${path}" "${TEST_DIR}/rules.loaded"; then
            watched="${watched} ${path}"
        else
            missing="${missing} ${path}"
        fi
    done
    LOG_INFO "被监视:${watched:- <none>}; 未监视:${missing:- <none>}"
    if [ -n "${missing}" ]; then
        LOG_ERROR "身份文件未被审计规则监视:${missing} (期望 ${TARGET_FILES} 都出现在 auditctl -l 里, -w 或 -F path= 均可); cmdline: ${cmdline}; 已加载规则: $(head -n 10 "${TEST_DIR}/rules.loaded" | tr '\n' '|' | head -c 500)"
    fi

    [ -z "${missing}" ]
    result=$?
    CHECK_RESULT "${result}" 0 0 "object=身份文件监视 expected ${TARGET_FILES} 都在已加载审计规则里 actual 未监视:${missing:- <none>} 已监视:${watched:- <none>} (auditctl -l rc=${list_rc}); cmdline: ${cmdline}" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
