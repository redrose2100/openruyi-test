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
# @Desc      :   Security test: pam_faillock and pam_tally2 are never wired into the same auth stack
# @TC        :   TC-SEC-AP-10
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/security_auth_pam_10_faillock_tally2_exclusive"

# 判据：同一个 auth 栈（system-auth / password-auth）里不能同时出现
# pam_faillock.so 与 pam_tally2.so。两者各自维护失败计数，同时启用时后跑的模块
# 会把前者的计数覆盖/清零，锁定阈值实际不生效——这是"SELinux 式"的假加固。
# 只在 auth 行里看，注释行与 account/password 行不算"启用认证计数"。
function counter_modules() {
    local pam_file=$1
    timeout 20 awk '
        /^[[:space:]]*#/ { next }
        /^[[:space:]]*auth[[:space:]]/ {
            if ($0 ~ /pam_faillock\.so/) { fl = 1 }
            if ($0 ~ /pam_tally2\.so/) { t2 = 1 }
        }
        END { printf "%d %d\n", fl + 0, t2 + 0 }
    ' "${pam_file}"
}

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    if [ "$(timeout 10 id -u)" -ne 0 ]; then
        LOG_ERROR "前置校验失败: 需要 root 读 /etc/pam.d (期望 uid=0, 实测 uid=$(timeout 10 id -u))"
        exit 1
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    stacks=""
    checked=0
    both_stacks=""
    for pam_file in /etc/pam.d/system-auth /etc/pam.d/password-auth; do
        [ -f "${pam_file}" ] || continue
        checked=$((checked + 1))
        read -r fl t2 < <(counter_modules "${pam_file}")
        fl=${fl:-0}
        t2=${t2:-0}
        stacks="${stacks} ${pam_file#/etc/pam.d/}(faillock=${fl},tally2=${t2})"
        if [ "${fl}" -eq 1 ] && [ "${t2}" -eq 1 ]; then
            both_stacks="${both_stacks} ${pam_file}"
        fi
        # 同一份栈里 pam_faillock 出现两次（preauth + authfail）是正常用法，不重复计。
    done
    LOG_INFO "检查的认证栈:${stacks:- <无>}"

    verdict=0
    [ "${checked}" -ge 1 ] || verdict=1
    [ -z "${both_stacks}" ] || verdict=1

    test "${verdict}" -eq 0
    CHECK_RESULT $? 0 0 "object=认证栈的失败计数模块 expected pam_faillock 与 pam_tally2 不同时启用(共检查 ${checked} 个栈) actual 同时存在:${both_stacks:- 无} 明细:${stacks:- <无>}"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
