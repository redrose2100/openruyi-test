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
# @Desc      :   Security test: pam_limits really applies limits.conf to a new session (ulimit -n == configured)
# @TC        :   TC-SEC-AP-08
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=180
TEST_DIR="/tmp/security_auth_pam_08_pam_limits"
TMP_USER="secap08usr"
NOFILE_LIMIT=4096
LIMITS_CONF=/etc/security/limits.conf

# 判据：临时在 limits.conf 末尾给 `*` 设 nofile=4096，然后用 su 打开一个真实会话
# 取 `ulimit -n`（pam_limits 只在会话建立时生效，读文件不算生效值）。
# 取值必须正好是 4096；不一致说明 pam_limits 没有作用到会话（未接线/顺序错/格式错）。
# post_test 用备份逐字还原 limits.conf，不覆盖原有内容。
function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    if [ "$(timeout 10 id -u)" -ne 0 ]; then
        LOG_ERROR "前置校验失败: 需要 root 改 limits.conf 并建账号 (期望 uid=0, 实测 uid=$(timeout 10 id -u))"
        exit 1
    fi
    if [ ! -f "${LIMITS_CONF}" ]; then
        LOG_ERROR "前置校验失败: ${LIMITS_CONF} 不存在 (期望 pam 提供, 实测缺失)"
        exit 1
    fi
    if ! command -v su >/dev/null 2>&1 || ! command -v useradd >/dev/null 2>&1; then
        LOG_ERROR "前置校验失败: su/useradd 不存在 (期望 util-linux+shadow 提供, 实测 command -v 为空)"
        exit 1
    fi
    timeout 20 cp -p "${LIMITS_CONF}" "${TEST_DIR}/limits.conf.bak"
    if [ $? -ne 0 ]; then
        LOG_ERROR "前置校验失败: 备份 ${LIMITS_CONF} 失败 (期望 cp rc=0, 实测非 0), 不能在不备份的情况下改系统文件"
        exit 1
    fi
    printf '%s\n' "# security-test TC-SEC-AP-08 temporary limits" '* soft nofile 4096' '* hard nofile 4096' >>"${LIMITS_CONF}"

    timeout 30 getent passwd "${TMP_USER}" >/dev/null 2>&1 && timeout 30 userdel -r "${TMP_USER}" >/dev/null 2>&1
    if ! timeout 30 useradd -m -s /bin/bash "${TMP_USER}"; then
        LOG_ERROR "前置校验失败: useradd ${TMP_USER} 失败 (期望 rc=0, 实测非 0)"
        exit 1
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    timeout 60 su "${TMP_USER}" -c 'ulimit -n' >"${TEST_DIR}/ulimit.out" 2>"${TEST_DIR}/ulimit.err"
    su_rc=$?
    actual_limit=$(timeout 10 awk '/^[0-9]+$/ { value = $1 } END { print value }' "${TEST_DIR}/ulimit.out")
    LOG_INFO "su ${TMP_USER} -c 'ulimit -n' rc=${su_rc} 实测='${actual_limit:-<无输出>}' stderr='$(timeout 10 tr '\n' ' ' <"${TEST_DIR}/ulimit.err" | head -c 300)'"

    verdict=0
    [ "${su_rc}" -eq 0 ] || verdict=1
    [ "${actual_limit:-none}" = "${NOFILE_LIMIT}" ] || verdict=1

    test "${verdict}" -eq 0
    CHECK_RESULT $? 0 0 "object=pam_limits(limits.conf '* nofile ${NOFILE_LIMIT}') 的会话生效值 expected ulimit -n = ${NOFILE_LIMIT} actual '${actual_limit:-<无输出>}'(su rc=${su_rc}) stderr='$(timeout 10 tr '\n' ' ' <"${TEST_DIR}/ulimit.err" | head -c 200)'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    if [ -f "${TEST_DIR}/limits.conf.bak" ]; then
        timeout 20 cp -p "${TEST_DIR}/limits.conf.bak" "${LIMITS_CONF}"
        LOG_INFO "已用备份还原 ${LIMITS_CONF}"
    fi
    timeout 30 getent passwd "${TMP_USER}" >/dev/null 2>&1 && timeout 30 userdel -r "${TMP_USER}" >/dev/null 2>&1
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
