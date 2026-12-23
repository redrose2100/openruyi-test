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
# @Desc      :   Security test: su refuses a non-wheel account even when the target password is correct
# @TC        :   TC-SEC-APR-05
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=180
TEST_DIR="/tmp/security_auth_privilege_05_su_wheel_restricted"
TMP_USER="secapr05usr"
TMP_PW='SecId-2026-Pw#5'
WHEEL_GROUP="wheel"

# 判据（行为面）：非 wheel 账号执行 `su` 必须失败。
# 为了让"失败"只可能来自 pam_wheel 而不是"口令不知道"，目标账号就选这个临时账号自己，
# 口令是已知的：如果 su 返回成功，说明非 wheel 用户能凭口令切到别的会话身份（含 root
# 的同 UID 语义），wheel 收敛不成立；返回非 0 才算 pam_wheel 真的在拦。
function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    if [ "$(timeout 10 id -u)" -ne 0 ]; then
        LOG_ERROR "前置校验失败: 需要 root 创建账号并以非 root 身份跑 su (期望 uid=0, 实测 uid=$(timeout 10 id -u))"
        exit 1
    fi
    if ! command -v su >/dev/null 2>&1 || ! command -v useradd >/dev/null 2>&1 || ! command -v chpasswd >/dev/null 2>&1; then
        LOG_ERROR "前置校验失败: su/useradd/chpasswd 缺失 (期望 util-linux+shadow 提供, 实测 command -v 为空)"
        exit 1
    fi
    if ! timeout 20 getent group "${WHEEL_GROUP}" >/dev/null 2>&1; then
        LOG_ERROR "前置校验失败: ${WHEEL_GROUP} 组不存在 (期望发行版提供管理组, 实测 getent group 为空)"
        exit 1
    fi
    timeout 30 getent passwd "${TMP_USER}" >/dev/null 2>&1 && timeout 30 userdel -r "${TMP_USER}" >/dev/null 2>&1
    if ! timeout 30 useradd -m -s /bin/bash "${TMP_USER}"; then
        LOG_ERROR "前置校验失败: useradd ${TMP_USER} 失败 (期望 rc=0, 实测非 0)"
        exit 1
    fi
    if ! printf '%s:%s\n' "${TMP_USER}" "${TMP_PW}" | timeout 30 chpasswd; then
        LOG_ERROR "前置校验失败: 无法为 ${TMP_USER} 设置口令 (期望 chpasswd rc=0, 实测非 0)"
        exit 1
    fi
    if timeout 20 id -nG "${TMP_USER}" | timeout 10 tr ' ' '\n' | timeout 10 grep -qx "${WHEEL_GROUP}"; then
        LOG_ERROR "前置校验失败: ${TMP_USER} 意外属于 ${WHEEL_GROUP}, 非 wheel 前提不成立"
        exit 1
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    # 外层 su 由 root 执行（免密）切到临时账号，内层 su 是该账号发起的真实认证。
    printf '%s\n' "${TMP_PW}" | timeout 60 su "${TMP_USER}" -c "su -c true ${TMP_USER}" >"${TEST_DIR}/su.out" 2>&1
    su_rc=$?
    LOG_INFO "非 wheel 账号 ${TMP_USER} 发起 su rc=${su_rc} 输出='$(timeout 10 tr '\n' '|' <"${TEST_DIR}/su.out" | timeout 10 head -c 400)'"
    LOG_INFO "pam.d/su 原文:"$'\n'"$(timeout 10 grep -vE '^[[:space:]]*#' /etc/pam.d/su 2>/dev/null | timeout 10 tr '\n' '|' | timeout 10 head -c 400)"

    test "${su_rc}" -ne 0
    CHECK_RESULT $? 0 0 "object=非 wheel 账号执行 su expected 失败(rc != 0) actual rc=${su_rc} 输出='$(timeout 10 tr '\n' '|' <"${TEST_DIR}/su.out" | timeout 10 head -c 400)'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 30 getent passwd "${TMP_USER}" >/dev/null 2>&1 && timeout 30 userdel -r "${TMP_USER}" >/dev/null 2>&1
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
