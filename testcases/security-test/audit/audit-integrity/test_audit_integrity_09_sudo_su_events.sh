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
# @Desc      :   Security test: privilege escalation through sudo/su is auditable, i.e. ausearch finds a USER_CMD or USER_AUTH record after a real invocation
# @TC        :   TC-SEC-AI-09
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=240

TEST_DIR="/tmp/sec_audit_integrity_09_sudo_su_events"

# 判据：真实调用一次 sudo / su，然后 `ausearch` 必须能在最近记录里取到
# USER_CMD 或 USER_AUTH 事件。取不到 = 提权动作不留痕。
# 本环境 cmdline 常带 audit=0，auditd 起不来 → 一定取不到记录，判红是预期；
# 失败消息必须打印 /proc/cmdline 与 auditctl -s 便于归因。

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function search_events() {
    local message=$1 out_file=$2
    timeout 60 ausearch -ts recent -m "${message}" >"${out_file}" 2>"${out_file}.err"
    printf '%s' "$?"
}

function run_test() {
    LOG_INFO "Start to run test."

    cmdline=$(timeout 10 tr -d '\000' < /proc/cmdline 2>/dev/null)
    LOG_INFO "cmdline: ${cmdline}"

    for tool in ausearch auditctl; do
        if ! command -v "${tool}" >/dev/null 2>&1; then
            install_rc=0
            (DNF_INSTALL "audit") || install_rc=$?
            LOG_INFO "DNF_INSTALL audit rc=${install_rc} (缺 ${tool})"
            break
        fi
    done
    missing=""
    for tool in ausearch auditctl; do
        command -v "${tool}" >/dev/null 2>&1 || missing="${missing} ${tool}"
    done
    if [ -n "${missing}" ]; then
        available=$(timeout 60 dnf list --available audit 2>&1 | tr '\n' ' ' | head -c 600)
        LOG_ERROR "前置缺失:${missing} 不可用 (期望 DNF_INSTALL audit 后可用, 实测缺失); dnf list --available audit 原文: ${available}; cmdline: ${cmdline}"
        exit 1
    fi

    if ! command -v sudo >/dev/null 2>&1; then
        install_rc=0
        (DNF_INSTALL "sudo") || install_rc=$?
        LOG_INFO "DNF_INSTALL sudo rc=${install_rc}"
    fi

    # 真实制造一次提权动作：sudo 走 libaudit 写 USER_CMD；su 认证失败/成功走
    # pam 的 USER_AUTH/USER_ACCT。两者任一留痕即通过，所以都试一次，返回码不判。
    if command -v sudo >/dev/null 2>&1; then
        timeout 30 sudo -n -u nobody true >"${TEST_DIR}/sudo.out" 2>"${TEST_DIR}/sudo.err"
        LOG_INFO "sudo -n -u nobody true rc=$? (仅用于产生审计事件, 不判成功与否): $(tr '\n' ' ' <"${TEST_DIR}/sudo.err" | head -c 300)"
    fi
    if command -v su >/dev/null 2>&1; then
        timeout 30 su -s /bin/true nobody -c true >"${TEST_DIR}/su.out" 2>"${TEST_DIR}/su.err"
        LOG_INFO "su -s /bin/true nobody -c true rc=$? (同上): $(tr '\n' ' ' <"${TEST_DIR}/su.err" | head -c 300)"
    fi

    found=0
    attempt=1
    while [ "${attempt}" -le 10 ]; do
        user_cmd_rc=$(search_events USER_CMD "${TEST_DIR}/usercmd.out")
        user_auth_rc=$(search_events USER_AUTH "${TEST_DIR}/userauth.out")
        found=$((found + $(grep -c 'type=USER_CMD' "${TEST_DIR}/usercmd.out" 2>/dev/null) + $(grep -c 'type=USER_AUTH' "${TEST_DIR}/userauth.out" 2>/dev/null)))
        [ "${found}" -ge 1 ] && break
        sleep 2
        attempt=$((attempt + 1))
    done
    LOG_INFO "ausearch 结果: USER_CMD rc=${user_cmd_rc} USER_AUTH rc=${user_auth_rc}, 命中记录 ${found} 条; auditd='$(timeout 30 systemctl is-active auditd 2>/dev/null)' auditctl -s: $(timeout 30 auditctl -s 2>&1 | tr '\n' ';' | head -c 300)"
    if [ "${found}" -eq 0 ]; then
        LOG_ERROR "提权动作未留审计记录: ausearch 在最近记录里找不到 USER_CMD/USER_AUTH (期望 >=1 条); cmdline: ${cmdline}; USER_CMD stderr: $(tr '\n' ' ' <"${TEST_DIR}/usercmd.out.err" | head -c 200); USER_AUTH stderr: $(tr '\n' ' ' <"${TEST_DIR}/userauth.out.err" | head -c 200)"
    fi

    [ "${found}" -ge 1 ]
    result=$?
    CHECK_RESULT "${result}" 0 0 "object=sudo/su 审计事件 expected ausearch -ts recent -m USER_CMD/USER_AUTH 至少 1 条 actual ${found} 条 (USER_CMD rc=${user_cmd_rc}, USER_AUTH rc=${user_auth_rc}); cmdline: ${cmdline}" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
