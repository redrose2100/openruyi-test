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
# @Desc      :   Security test: PASS_MIN_DAYS >= 1 and a freshly created account inherits it
# @TC        :   TC-SEC-AI-05
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=120
TEST_DIR="/tmp/security_account_identity_05_pass_min_days"
TMP_USER="secai05usr"

# 判据：PASS_MIN_DAYS 必须 >= 1（CIS 5.4.1.4），否则用户可以连续改口令绕过历史/老化；
# 同时新建账号的 chage 生效值必须等于 login.defs，证明参数确实生效。
function login_defs_value() {
    local key=$1 defs=$2
    timeout 10 awk -v k="${key}" '$1 == k { print $2; exit }' "${defs}"
}

function chage_days() {
    local user=$1 label=$2
    timeout 20 env LC_ALL=C chage -l "${user}" 2>/dev/null |
        timeout 10 awk -F: -v l="${label}" 'index($1, l) == 1 { gsub(/[ \t]/, "", $2); print $2; exit }'
}

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    if [ "$(timeout 10 id -u)" -ne 0 ]; then
        LOG_ERROR "前置校验失败: 需要 root 创建账号并读 /etc/login.defs (期望 uid=0, 实测 uid=$(timeout 10 id -u))"
        exit 1
    fi
    if ! command -v useradd >/dev/null 2>&1 || ! command -v chage >/dev/null 2>&1; then
        LOG_ERROR "前置校验失败: useradd/chage 不存在 (期望 shadow 提供, 实测 command -v 为空)"
        exit 1
    fi
    timeout 30 getent passwd "${TMP_USER}" >/dev/null 2>&1 && timeout 30 userdel -r "${TMP_USER}" >/dev/null 2>&1
    if ! timeout 30 useradd -M -s /usr/sbin/nologin "${TMP_USER}"; then
        LOG_ERROR "前置校验失败: useradd ${TMP_USER} 失败 (期望 rc=0, 实测非 0)"
        exit 1
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    defs_value=$(login_defs_value PASS_MIN_DAYS /etc/login.defs)
    effective_value=$(chage_days "${TMP_USER}" "Minimum number of days between password change")
    LOG_INFO "login.defs PASS_MIN_DAYS='${defs_value}', ${TMP_USER} chage 最小值='${effective_value}'"

    verdict=0
    case "${defs_value}" in
        '' | *[!0-9]*) verdict=1 ;;
        *) [ "${defs_value}" -ge 1 ] || verdict=1 ;;
    esac
    [ "${defs_value}" = "${effective_value}" ] || verdict=1

    test "${verdict}" -eq 0
    CHECK_RESULT $? 0 0 "object=PASS_MIN_DAYS expected >=1 且新账号 chage 实测值与之相同 actual login.defs='${defs_value}' chage(${TMP_USER})='${effective_value}'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 30 getent passwd "${TMP_USER}" >/dev/null 2>&1 && timeout 30 userdel -r "${TMP_USER}" >/dev/null 2>&1
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
