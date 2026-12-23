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
# @Desc      :   Security test: every interactive account (uid 0 or >= 1000) uses a shell listed in /etc/shells
# @TC        :   TC-SEC-AI-03
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/security_account_identity_03_login_shell_listed"

# 判据：可登录账号 = uid 0 或 uid >= 1000 的账号；它们的登录 shell 必须出现在
# /etc/shells 里（ftpusers/shells 是登录程序的白名单来源，不在名单里的 shell 会让
# 账号行为与发行版声明不一致）。系统账号（0 < uid < 1000）由 AI-07 单独判，
# 这里不重复计入。
function unlisted_login_shells() {
    local shells_file=$1 passwd_source=$2
    timeout 20 awk -F: '
        FNR == NR {
            sub(/\r$/, "", $0)
            if ($0 != "" && $0 !~ /^[[:space:]]*#/) { listed[$0] = 1 }
            next
        }
        $1 ~ /^\+/ { next }
        ($3 == 0 || $3 >= 1000) && $7 != "" && !($7 in listed) {
            printf "%s %s\n", $1, $7
        }
    ' "${shells_file}" "${passwd_source}"
}

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    if [ "$(timeout 10 id -u)" -ne 0 ]; then
        LOG_ERROR "前置校验失败: 需要 root 读取 /etc/shells 与账号库 (期望 uid=0, 实测 uid=$(timeout 10 id -u))"
        exit 1
    fi
    if [ ! -f /etc/shells ]; then
        LOG_ERROR "前置校验失败: /etc/shells 不存在 (期望 file 存在且列出 /bin/bash, 实测缺失)"
        exit 1
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    timeout 30 getent passwd >"${TEST_DIR}/passwd.ent" 2>"${TEST_DIR}/getent.err"
    getent_rc=$?
    if [ "${getent_rc}" -ne 0 ]; then
        LOG_ERROR "前置校验失败: getent passwd 失败 (期望 rc=0, 实测 rc=${getent_rc}) stderr='$(timeout 10 tr '\n' ' ' <"${TEST_DIR}/getent.err")'"
        exit 1
    fi

    unlisted_login_shells /etc/shells "${TEST_DIR}/passwd.ent" >"${TEST_DIR}/bad.list"
    bad_count=$(timeout 10 wc -l <"${TEST_DIR}/bad.list")
    LOG_INFO "/etc/shells 未列出的可登录账号 ${bad_count} 个: $(timeout 10 tr '\n' ' ' <"${TEST_DIR}/bad.list")"
    LOG_INFO "/etc/shells 内容: $(timeout 10 tr '\n' ' ' </etc/shells)"

    test "${bad_count}" -eq 0
    CHECK_RESULT $? 0 0 "object=可登录账号(uid 0 或 >=1000)的 shell 是否在 /etc/shells expected 0 个未列出 actual ${bad_count} 个: $(timeout 10 tr '\n' ' ' <"${TEST_DIR}/bad.list")"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
