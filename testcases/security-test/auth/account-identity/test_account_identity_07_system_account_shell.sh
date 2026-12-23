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
# @Desc      :   Security test: system accounts (0 < uid < 1000) never carry an interactive login shell
# @TC        :   TC-SEC-AI-07
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/security_account_identity_07_system_account_shell"

# 判据：0 < uid < 1000 的系统账号，shell 必须是"不能交互登录"的那一类：
#   nologin / false / sync / halt / shutdown。
# 后两者是 RHEL 系（含 openRuyi 26.11，实测 /etc/passwd 里 shutdown:x:6:…:/sbin/shutdown、
# halt:x:7:…:/sbin/halt）的标准系统账号 shell，只执行单一关机动作，不能拿来做交互登录，
# 因此与 nologin/false/sync 同列；把它们判红会把发行版的标准账号报成缺口。
# shell 字段为空按 /bin/sh 处理（passwd(5) 的默认值），属于违规。
function bad_system_accounts() {
    local passwd_source=$1
    timeout 20 awk -F: '
        $1 ~ /^\+/ { next }
        $3 > 0 && $3 < 1000 {
            shell = $7 == "" ? "/bin/sh" : $7
            n = split(shell, parts, "/")
            base = parts[n]
            if (base != "nologin" && base != "false" && base != "sync" && base != "halt" && base != "shutdown") {
                printf "%s(%s) %s\n", $1, $3, shell
            }
        }
    ' "${passwd_source}"
}

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    if [ "$(timeout 10 id -u)" -ne 0 ]; then
        LOG_ERROR "前置校验失败: 需要 root 枚举账号库 (期望 uid=0, 实测 uid=$(timeout 10 id -u))"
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

    bad_system_accounts "${TEST_DIR}/passwd.ent" >"${TEST_DIR}/bad.list"
    bad_count=$(timeout 10 wc -l <"${TEST_DIR}/bad.list")
    LOG_INFO "带交互 shell 的系统账号 ${bad_count} 个: $(timeout 10 tr '\n' ' ' <"${TEST_DIR}/bad.list")"

    test "${bad_count}" -eq 0
    CHECK_RESULT $? 0 0 "object=系统账号(0<uid<1000) 的 shell expected 均为 nologin/false/sync/halt/shutdown actual ${bad_count} 个不是: $(timeout 10 tr '\n' ' ' <"${TEST_DIR}/bad.list")"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
