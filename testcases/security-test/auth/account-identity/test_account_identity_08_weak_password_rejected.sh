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
# @Desc      :   Security test: all 20 dictionary passwords are rejected when changing a real account password
# @TC        :   TC-SEC-AI-08
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=240
TEST_DIR="/tmp/security_account_identity_08_weak_password_rejected"
TMP_USER="secai08usr"
SCRIPT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
WEAK_FILE="${SCRIPT_DIR}/data/weak20.txt"
STRONG_PW='SecId-2026-Strong#1'

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    if [ "$(timeout 10 id -u)" -ne 0 ]; then
        LOG_ERROR "前置校验失败: 需要 root 创建账号并改口令 (期望 uid=0, 实测 uid=$(timeout 10 id -u))"
        exit 1
    fi
    if ! command -v chpasswd >/dev/null 2>&1 || ! command -v useradd >/dev/null 2>&1; then
        LOG_ERROR "前置校验失败: chpasswd/useradd 不存在 (期望 shadow 提供, 实测 command -v 为空)"
        exit 1
    fi
    if [ ! -f "${WEAK_FILE}" ]; then
        LOG_ERROR "前置校验失败: 弱口令字典缺失 ${WEAK_FILE} (期望随用例入库的 20 条, 实测文件不存在)"
        exit 1
    fi
    timeout 10 grep -vE '^[[:space:]]*(#|$)' "${WEAK_FILE}" >"${TEST_DIR}/dict.txt"
    dict_total=$(timeout 10 wc -l <"${TEST_DIR}/dict.txt")
    if [ "${dict_total}" -ne 20 ]; then
        LOG_ERROR "前置校验失败: 弱口令字典条目数 expected 20 actual ${dict_total} (字典被截断时断言会漏掉真实放行, fail-closed)"
        exit 1
    fi

    timeout 30 getent passwd "${TMP_USER}" >/dev/null 2>&1 && timeout 30 userdel -r "${TMP_USER}" >/dev/null 2>&1
    if ! timeout 30 useradd -M -s /usr/sbin/nologin "${TMP_USER}"; then
        LOG_ERROR "前置校验失败: useradd ${TMP_USER} 失败 (期望 rc=0, 实测非 0)"
        exit 1
    fi
    # 正对照：强口令必须能设置成功。若连强口令都被拒，说明 chpasswd 这条通道整体不可用，
    # 后面 20 条"被拒"不能算策略生效（否则负向断言恒真）。
    printf '%s:%s\n' "${TMP_USER}" "${STRONG_PW}" | timeout 30 chpasswd >"${TEST_DIR}/strong.out" 2>&1
    strong_rc=$?
    if [ "${strong_rc}" -ne 0 ]; then
        LOG_ERROR "前置校验失败: 强口令设置被拒, chpasswd 通道不可用 (期望 rc=0, 实测 rc=${strong_rc}) output='$(timeout 10 tr '\n' ' ' <"${TEST_DIR}/strong.out")'"
        exit 1
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    accepted=""
    accepted_count=0
    rejected_count=0
    attempts=0
    while IFS= read -r weak_pw; do
        [ -z "${weak_pw}" ] && continue
        attempts=$((attempts + 1))
        printf '%s:%s\n' "${TMP_USER}" "${weak_pw}" | timeout 20 chpasswd >"${TEST_DIR}/try_${attempts}.out" 2>&1
        pw_rc=$?
        if [ "${pw_rc}" -eq 0 ]; then
            accepted_count=$((accepted_count + 1))
            accepted="${accepted} ${weak_pw}"
            LOG_WARN "弱口令被接受: #${attempts} '${weak_pw}'"
        else
            rejected_count=$((rejected_count + 1))
        fi
    done <"${TEST_DIR}/dict.txt"

    LOG_INFO "弱口令尝试 ${attempts} 条: 被拒 ${rejected_count} 条, 被接受 ${accepted_count} 条:${accepted}"

    verdict=0
    [ "${attempts}" -eq 20 ] || verdict=1
    [ "${accepted_count}" -eq 0 ] || verdict=1

    test "${verdict}" -eq 0
    CHECK_RESULT $? 0 0 "object=弱口令字典(20 条) 逐个 chpasswd expected 20/20 被拒 actual 尝试 ${attempts} 条, 被拒 ${rejected_count} 条, 被接受 ${accepted_count} 条:${accepted}"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 30 getent passwd "${TMP_USER}" >/dev/null 2>&1 && timeout 30 userdel -r "${TMP_USER}" >/dev/null 2>&1
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
