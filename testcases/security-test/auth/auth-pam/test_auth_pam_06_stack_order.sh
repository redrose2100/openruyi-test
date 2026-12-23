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
# @Desc      :   Security test: pam_faillock runs before pam_unix in the auth stack
# @TC        :   TC-SEC-AP-06
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/security_auth_pam_06_stack_order"

# 判据：auth 栈里 pam_faillock.so 必须先于 pam_unix.so。
# 反过来（unix 先校验口令、faillock 后置）时，锁定检查只发生在口令已经验证之后，
# 攻击者仍能继续尝试口令；顺序是这条防线是否成立的必要条件。
# PAM 栈顺序没有运行期查询接口（PAM 不暴露展开后的链），只能读栈文件；
# 这里读的是系统实际加载的 system-auth（不存在时回落 password-auth）。
function stack_order() {
    local pam_file=$1
    timeout 20 awk '
        /^[[:space:]]*#/ { next }
        /^[[:space:]]*auth[[:space:]]/ {
            if ($0 ~ /pam_faillock\.so/ && fl == 0) { fl = NR }
            if ($0 ~ /pam_unix\.so/ && un == 0) { un = NR }
        }
        END { print fl + 0, un + 0 }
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
    if [ -f /etc/pam.d/system-auth ]; then
        PAM_FILE=/etc/pam.d/system-auth
    elif [ -f /etc/pam.d/password-auth ]; then
        PAM_FILE=/etc/pam.d/password-auth
    else
        LOG_ERROR "前置校验失败: /etc/pam.d/system-auth 与 password-auth 都不存在 (期望发行版提供认证栈, 实测都缺失)"
        exit 1
    fi
    LOG_INFO "认证栈文件: ${PAM_FILE}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    read -r faillock_line unix_line < <(stack_order "${PAM_FILE}")
    faillock_line=${faillock_line:-0}
    unix_line=${unix_line:-0}
    LOG_INFO "${PAM_FILE}: pam_faillock 行号=${faillock_line}, pam_unix 行号=${unix_line}"
    LOG_INFO "auth 栈原文:"$'\n'"$(timeout 20 awk '/^[[:space:]]*auth[[:space:]]/ { printf "%d:%s\n", NR, $0 }' "${PAM_FILE}")"

    verdict=0
    [ "${faillock_line}" -gt 0 ] || verdict=1
    [ "${unix_line}" -gt 0 ] || verdict=1
    { [ "${faillock_line}" -gt 0 ] && [ "${unix_line}" -gt "${faillock_line}" ]; } || verdict=1

    test "${verdict}" -eq 0
    CHECK_RESULT $? 0 0 "object=${PAM_FILE} auth 栈顺序 expected pam_faillock 存在且行号小于 pam_unix actual faillock=${faillock_line} unix=${unix_line}"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
