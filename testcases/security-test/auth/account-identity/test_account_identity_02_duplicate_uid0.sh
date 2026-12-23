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
# @Desc      :   Security test: uid 0 must be held by the single account root
# @TC        :   TC-SEC-AI-02
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/security_account_identity_02_duplicate_uid0"

# 判据：getent passwd（NSS 全量，含 LDAP/sss 后端的账号）里 uid=0 的账号
# 必须恰好一个，且名字是 root。只看 /etc/passwd 文本会漏掉 NSS 提供的 root 副本。
function uid0_accounts() {
    timeout 30 getent passwd 2>"${TEST_DIR}/getent.err" | timeout 20 awk -F: '$3 == 0 { print $1 }'
}

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    if [ "$(timeout 10 id -u)" -ne 0 ]; then
        LOG_ERROR "前置校验失败: 需要 root 查询 getent passwd (期望 uid=0, 实测 uid=$(timeout 10 id -u))"
        exit 1
    fi
    if ! command -v getent >/dev/null 2>&1; then
        LOG_ERROR "前置校验失败: getent 不存在 (期望 glibc-common 提供 getent, 实测 command -v getent 为空)"
        exit 1
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    uid0_accounts >"${TEST_DIR}/uid0.list"
    getent_rc=${PIPESTATUS[0]}
    awk_rc=${PIPESTATUS[1]}
    if [ "${getent_rc}" -ne 0 ] || [ "${awk_rc}" -ne 0 ]; then
        LOG_ERROR "前置校验失败: getent passwd 枚举失败 (期望 getent rc=0/awk rc=0, 实测 rc=${getent_rc}/${awk_rc}) stderr='$(timeout 10 tr '\n' ' ' <"${TEST_DIR}/getent.err")'"
        exit 1
    fi
    uid0_count=$(timeout 10 wc -l <"${TEST_DIR}/uid0.list")
    uid0_names=$(timeout 10 tr '\n' ' ' <"${TEST_DIR}/uid0.list")
    LOG_INFO "uid=0 账号 ${uid0_count} 个: ${uid0_names}"

    [ "${uid0_count}" -eq 1 ] && [ "$(timeout 10 tr -d '\n' <"${TEST_DIR}/uid0.list")" = "root" ]
    CHECK_RESULT $? 0 0 "object=getent passwd 中 uid=0 的账号 expected 恰好 1 个且为 root actual ${uid0_count} 个: ${uid0_names}"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

# 离线自证：喂 fixture 给同一个判定函数，证明"第二个 uid=0 账号必须判红"。
# mugen 以 `bash <本文件>` 无参数调用，不会进入这个分支。
function uid0_selftest() {
    local tmp failures=0 verdict
    tmp=$(mktemp -d)

    # 1) 只有 root 持 uid 0 -> 必须绿
    printf '%s\n' 'root:x:0:0:Super User:/root:/bin/bash' 'openruyi:x:1000:1000::/home/openruyi:/bin/bash' >"${tmp}/passwd.clean"
    count=$(timeout 10 awk -F: '$3 == 0 { print $1 }' "${tmp}/passwd.clean" | timeout 10 wc -l)
    names=$(timeout 10 awk -F: '$3 == 0 { print $1 }' "${tmp}/passwd.clean" | timeout 10 tr '\n' ' ')
    verdict=0
    { [ "${count}" -eq 1 ] && [ "$(printf '%s' "${names}" | timeout 10 tr -d ' ')" = "root" ]; } || verdict=1
    if [ "${verdict}" -eq 0 ]; then
        printf 'PASS 用例1(仅 root 应绿): count=%s\n' "${count}"
    else
        printf 'FAIL 用例1(仅 root 应绿): count=%s names=%s\n' "${count}" "${names}"
        failures=$((failures + 1))
    fi

    # 2) 出现第二个 uid=0 账号（toor）-> 必须判红
    printf '%s\n' 'root:x:0:0:Super User:/root:/bin/bash' 'toor:x:0:0::/root:/bin/bash' >"${tmp}/passwd.dup"
    count=$(timeout 10 awk -F: '$3 == 0 { print $1 }' "${tmp}/passwd.dup" | timeout 10 wc -l)
    names=$(timeout 10 awk -F: '$3 == 0 { print $1 }' "${tmp}/passwd.dup" | timeout 10 tr '\n' ' ')
    verdict=0
    { [ "${count}" -eq 1 ] && [ "$(printf '%s' "${names}" | timeout 10 tr -d ' ')" = "root" ]; } || verdict=1
    if [ "${verdict}" -ne 0 ]; then
        printf 'PASS 用例2(第二个 uid0 应红): count=%s names=%s\n' "${count}" "${names}"
    else
        printf 'FAIL 用例2(第二个 uid0 应红): count=%s names=%s\n' "${count}" "${names}"
        failures=$((failures + 1))
    fi

    timeout 10 rm -rf "${tmp}"
    if [ "${failures}" -ne 0 ]; then
        printf '自测失败: %s 项与预期不符\n' "${failures}"
        return 1
    fi
    printf '自测通过: 2/2\n'
    return 0
}

case "${1:-}" in
    --fixture-selftest)
        uid0_selftest
        exit $?
        ;;
esac

main "$@"
