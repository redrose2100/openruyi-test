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
# @Desc      :   Security test: pam_pwhistory refuses to reuse the previous password of an account
# @TC        :   TC-SEC-AP-04
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=240
TEST_DIR="/tmp/security_auth_pam_04_pwhistory_reuse"
TMP_USER="secap04usr"
PW_OLD='SecId-2026-Old#A1'
PW_NEW='SecId-2026-New#B2'

# 判据（行为面，不是配置文本）：口令改两次，第二次改回上一条口令。
#   * 第一次 passwd 必须成功（否则历史记录没建立，后面的"被拒"无从谈起）；
#   * 第二次 passwd 必须非零退出；
#   * 且 /etc/shadow 的哈希必须与第二次尝试前逐字相同（真的没改成功，
#     而不是"改成功了但输出里恰好有 already used"）。
# passwd 需要终端交互，用 util-linux 的 script 造 pty，把两次输入喂进去。
function user_hash() {
    timeout 20 getent shadow "$1" 2>/dev/null | timeout 10 cut -d: -f2
}

function set_password_via_pam() {
    local user=$1 new_pw=$2 out_file=$3
    printf '%s\n%s\n' "${new_pw}" "${new_pw}" |
        timeout 60 env LC_ALL=C script -q -e -c "passwd ${user}" /dev/null >"${out_file}" 2>&1
}

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    if [ "$(timeout 10 id -u)" -ne 0 ]; then
        LOG_ERROR "前置校验失败: 需要 root 创建账号并改口令 (期望 uid=0, 实测 uid=$(timeout 10 id -u))"
        exit 1
    fi
    if ! command -v script >/dev/null 2>&1; then
        LOG_ERROR "前置校验失败: script 不存在 (期望 util-linux 提供 pty 驱动, 实测 command -v script 为空)"
        exit 1
    fi
    if ! command -v passwd >/dev/null 2>&1 || ! command -v useradd >/dev/null 2>&1; then
        LOG_ERROR "前置校验失败: passwd/useradd 不存在 (期望 shadow 提供, 实测 command -v 为空)"
        exit 1
    fi
    if ! timeout 20 script --help 2>&1 | timeout 10 grep -q -- '--return'; then
        LOG_ERROR "前置校验失败: script 不支持 --return(-e)，无法取到 passwd 的真实退出码 (期望 util-linux >= 2.37)"
        exit 1
    fi

    timeout 30 getent passwd "${TMP_USER}" >/dev/null 2>&1 && timeout 30 userdel -r "${TMP_USER}" >/dev/null 2>&1
    if ! timeout 30 useradd -m -s /bin/bash "${TMP_USER}"; then
        LOG_ERROR "前置校验失败: useradd ${TMP_USER} 失败 (期望 rc=0, 实测非 0)"
        exit 1
    fi
    if ! printf '%s:%s\n' "${TMP_USER}" "${PW_OLD}" | timeout 30 chpasswd; then
        LOG_ERROR "前置校验失败: 无法为 ${TMP_USER} 设置初始口令 (期望 chpasswd rc=0, 实测非 0)"
        exit 1
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    # 第一次：PW_OLD -> PW_NEW，成功后 pam_pwhistory 才会把 PW_OLD 记进 /etc/security/opasswd。
    set_password_via_pam "${TMP_USER}" "${PW_NEW}" "${TEST_DIR}/change1.out"
    change1_rc=$?
    hash_mid=$(user_hash "${TMP_USER}")
    LOG_INFO "第一次改口令 rc=${change1_rc} 输出='$(timeout 10 tr '\n' '|' <"${TEST_DIR}/change1.out" | timeout 10 head -c 300)'"

    # 第二次：PW_NEW -> PW_OLD（重用上一条），必须被 pam_pwhistory 拒绝。
    set_password_via_pam "${TMP_USER}" "${PW_OLD}" "${TEST_DIR}/change2.out"
    change2_rc=$?
    hash_after=$(user_hash "${TMP_USER}")
    LOG_INFO "第二次改回旧口令 rc=${change2_rc} 输出='$(timeout 10 tr '\n' '|' <"${TEST_DIR}/change2.out" | timeout 10 head -c 300)'"
    LOG_INFO "第二次尝试前哈希前 10 字符='$(printf '%s' "${hash_mid}" | timeout 10 cut -c1-10)' 之后='$(printf '%s' "${hash_after}" | timeout 10 cut -c1-10)'"

    verdict=0
    [ "${change1_rc}" -eq 0 ] || verdict=1
    [ "${change2_rc}" -ne 0 ] || verdict=1
    [ -n "${hash_mid}" ] && [ "${hash_mid}" = "${hash_after}" ] || verdict=1

    test "${verdict}" -eq 0
    CHECK_RESULT $? 0 0 "object=pam_pwhistory 口令重用 expected 第二次改回上一条口令被拒且哈希不变 actual 第一次 rc=${change1_rc} 第二次 rc=${change2_rc} 哈希${hash_mid:+未变对照通过}（before='$(printf '%s' "${hash_mid}" | timeout 10 cut -c1-10)' after='$(printf '%s' "${hash_after}" | timeout 10 cut -c1-10)'); change2='$(timeout 10 tr '\n' '|' <"${TEST_DIR}/change2.out" | timeout 10 head -c 300)'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 30 getent passwd "${TMP_USER}" >/dev/null 2>&1 && timeout 30 userdel -r "${TMP_USER}" >/dev/null 2>&1
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
