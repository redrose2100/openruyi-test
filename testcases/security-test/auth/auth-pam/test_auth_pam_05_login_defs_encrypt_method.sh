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
# @Desc      :   Security test: login.defs ENCRYPT_METHOD is SHA512/YESCRYPT and new hashes follow it
# @TC        :   TC-SEC-AP-05
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=180
TEST_DIR="/tmp/security_auth_pam_05_login_defs_encrypt_method"
TMP_USER="secap05usr"
STRONG_PW='SecId-2026-Strong#1'

# 判据两个面：
#   1) /etc/login.defs 的 ENCRYPT_METHOD 只能是 YESCRYPT 或 SHA512（弱算法 MD5/SHA256/DES 判红）；
#   2) 新建账号实测哈希前缀必须与该声明一致（$y$/$gy$ = YESCRYPT，$6$ = SHA512），
#      证明该参数真的作用到新口令，而不是只写在文件里。
function hash_method() {
    case "$1" in
        \$y\$* | \$gy\$*) printf 'YESCRYPT' ;;
        \$6\$*) printf 'SHA512' ;;
        \$5\$*) printf 'SHA256' ;;
        \$1\$*) printf 'MD5' ;;
        *) printf 'UNKNOWN' ;;
    esac
}

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    if [ "$(timeout 10 id -u)" -ne 0 ]; then
        LOG_ERROR "前置校验失败: 需要 root 创建账号并读 /etc/login.defs (期望 uid=0, 实测 uid=$(timeout 10 id -u))"
        exit 1
    fi
    if [ ! -f /etc/login.defs ]; then
        LOG_ERROR "前置校验失败: /etc/login.defs 不存在 (期望 shadow 提供, 实测缺失)"
        exit 1
    fi
    if ! command -v useradd >/dev/null 2>&1 || ! command -v chpasswd >/dev/null 2>&1; then
        LOG_ERROR "前置校验失败: useradd/chpasswd 不存在 (期望 shadow 提供, 实测 command -v 为空)"
        exit 1
    fi
    timeout 30 getent passwd "${TMP_USER}" >/dev/null 2>&1 && timeout 30 userdel -r "${TMP_USER}" >/dev/null 2>&1
    if ! timeout 30 useradd -M -s /usr/sbin/nologin "${TMP_USER}"; then
        LOG_ERROR "前置校验失败: useradd ${TMP_USER} 失败 (期望 rc=0, 实测非 0)"
        exit 1
    fi
    if ! printf '%s:%s\n' "${TMP_USER}" "${STRONG_PW}" | timeout 30 chpasswd; then
        LOG_ERROR "前置校验失败: 无法为 ${TMP_USER} 设置口令, 拿不到实测哈希 (期望 chpasswd rc=0, 实测非 0)"
        exit 1
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    declared=$(timeout 10 awk '$1 == "ENCRYPT_METHOD" { print $2; exit }' /etc/login.defs)
    hash=$(timeout 20 getent shadow "${TMP_USER}" 2>/dev/null | timeout 10 cut -d: -f2)
    actual=$(hash_method "${hash}")
    LOG_INFO "login.defs ENCRYPT_METHOD='${declared}', ${TMP_USER} 实测哈希前缀='$(printf '%s' "${hash}" | timeout 10 cut -c1-4)' -> ${actual}"

    verdict=0
    case "${declared}" in
        YESCRYPT | SHA512) ;;
        *) verdict=1 ;;
    esac
    [ "${declared}" = "${actual}" ] || verdict=1

    test "${verdict}" -eq 0
    CHECK_RESULT $? 0 0 "object=login.defs ENCRYPT_METHOD expected YESCRYPT 或 SHA512 且新账号实测哈希与之一致 actual ENCRYPT_METHOD='${declared}' 实测='${actual}'(hash 前缀 '$(printf '%s' "${hash}" | timeout 10 cut -c1-4)')"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 30 getent passwd "${TMP_USER}" >/dev/null 2>&1 && timeout 30 userdel -r "${TMP_USER}" >/dev/null 2>&1
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
