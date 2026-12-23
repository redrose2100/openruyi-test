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
# @Desc      :   Security test: no account in /etc/shadow may have an empty password field
# @TC        :   TC-SEC-AI-01
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/security_account_identity_01_empty_password"

# 判据（只在字段层判定，不看 /etc/passwd 的 x 占位）：
#   第二字段为空字符串，或为 "NP"（无口令占位），即"空口令账号"；
#   以 ! / * 开头是锁定标记，等价于"没有可用口令"，不算空口令，不算违规。
# 入参是 shadow 文件路径，运行期传 /etc/shadow；离线自测传 fixture，
# 两者走同一个函数，判据不会因为自测而偏离实机路径。
function empty_password_accounts() {
    local shadow_file=$1
    timeout 20 awk -F: '($2 == "" || $2 == "NP") { print $1 }' "${shadow_file}"
}

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    if [ "$(timeout 10 id -u)" -ne 0 ]; then
        LOG_ERROR "前置校验失败: 需要 root 读取 /etc/shadow (期望 uid=0, 实测 uid=$(timeout 10 id -u))"
        exit 1
    fi
    if [ ! -r /etc/shadow ]; then
        LOG_ERROR "前置校验失败: /etc/shadow 不可读 (期望 -r /etc/shadow 成立, 实测不可读)"
        exit 1
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    empty_password_accounts /etc/shadow >"${TEST_DIR}/empty.list"
    parser_rc=$?
    if [ "${parser_rc}" -ne 0 ]; then
        LOG_ERROR "前置校验失败: 解析 /etc/shadow 失败 (期望 awk rc=0, 实测 rc=${parser_rc})"
        exit 1
    fi
    empty_count=$(timeout 10 wc -l <"${TEST_DIR}/empty.list")
    LOG_INFO "空口令账号 ${empty_count} 个: $(timeout 10 tr '\n' ' ' <"${TEST_DIR}/empty.list")"

    test "${empty_count}" -eq 0
    CHECK_RESULT $? 0 0 "object=/etc/shadow 空口令账号数 expected 0 actual ${empty_count}: $(timeout 10 tr '\n' ' ' <"${TEST_DIR}/empty.list")"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

# 离线自证：不碰真机，用 fixture 证明"空口令必须判红、锁定账号不算空口令"。
# mugen 以 `bash <本文件>` 无参数调用，不会进入这个分支。
function empty_password_selftest() {
    local tmp failures=0
    tmp=$(mktemp -d)

    # 1) 第二字段为空 -> 必须判红（1 个违规账号）
    printf '%s\n' 'root:$y$j9T$abc:19000:0:99999:7:::' 'weakuser::19000:0:99999:7:::' >"${tmp}/empty.shadow"
    empty_password_accounts "${tmp}/empty.shadow" >"${tmp}/empty.out"
    if [ "$(timeout 10 wc -l <"${tmp}/empty.out")" -eq 1 ] && timeout 10 grep -qx 'weakuser' "${tmp}/empty.out"; then
        printf 'PASS 用例1(空字段应红): %s\n' "$(timeout 10 tr '\n' ' ' <"${tmp}/empty.out")"
    else
        printf 'FAIL 用例1(空字段应红): hits=(%s)\n' "$(timeout 10 tr '\n' ' ' <"${tmp}/empty.out")"
        failures=$((failures + 1))
    fi

    # 2) 锁定账号（! / * / !!）不是空口令 -> 必须绿
    printf '%s\n' 'root:$y$j9T$abc:19000:0:99999:7:::' 'locked1:!$6$abc:19000:0:99999:7:::' 'locked2:*:19000:0:99999:7:::' 'locked3:!!:19000:0:99999:7:::' >"${tmp}/locked.shadow"
    empty_password_accounts "${tmp}/locked.shadow" >"${tmp}/locked.out"
    if [ "$(timeout 10 wc -l <"${tmp}/locked.out")" -eq 0 ]; then
        printf 'PASS 用例2(锁定账号应绿): 0 个命中\n'
    else
        printf 'FAIL 用例2(锁定账号应绿): hits=(%s)\n' "$(timeout 10 tr '\n' ' ' <"${tmp}/locked.out")"
        failures=$((failures + 1))
    fi

    # 3) NP 占位同样按空口令处理 -> 必须红
    printf '%s\n' 'npuser:NP:19000:0:99999:7:::' >"${tmp}/np.shadow"
    empty_password_accounts "${tmp}/np.shadow" >"${tmp}/np.out"
    if timeout 10 grep -qx 'npuser' "${tmp}/np.out"; then
        printf 'PASS 用例3(NP 应红): %s\n' "$(timeout 10 tr '\n' ' ' <"${tmp}/np.out")"
    else
        printf 'FAIL 用例3(NP 应红): hits=(%s)\n' "$(timeout 10 tr '\n' ' ' <"${tmp}/np.out")"
        failures=$((failures + 1))
    fi

    timeout 10 rm -rf "${tmp}"
    if [ "${failures}" -ne 0 ]; then
        printf '自测失败: %s 项与预期不符\n' "${failures}"
        return 1
    fi
    printf '自测通过: 3/3\n'
    return 0
}

case "${1:-}" in
    --fixture-selftest)
        empty_password_selftest
        exit $?
        ;;
esac

main "$@"
