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
# @Date      :   2026-12-24
# @License   :   Mulan PSL v2
# @Desc      :   Security test: unprivileged user namespaces are disabled or capped, so they cannot be used to widen the kernel attack surface
# @TC        :   TC-SEC-BCW2-21
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/boot/boot-chain-w2/boot_chain_w2_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/sec_boot_chain_w2_21_userns"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    clone_file=/proc/sys/kernel/unprivileged_userns_clone
    max_file=/proc/sys/user/max_user_namespaces
    clone_value="absent"
    max_value="absent"
    [ -r "${clone_file}" ] && clone_value=$(timeout 10 cat "${clone_file}" 2>/dev/null | tr -d '[:space:]')
    [ -r "${max_file}" ] && max_value=$(timeout 10 cat "${max_file}" 2>/dev/null | tr -d '[:space:]')
    LOG_INFO "unprivileged_userns_clone='${clone_value}' max_user_namespaces='${max_value}'"

    result=1
    if [ "${clone_value}" = "absent" ]; then
        # 主线内核没有 clone 开关时，退回命名空间上限：必须是正整数且不超过 65536。
        case "${max_value}" in
            '' | absent | *[!0-9]*)
                LOG_ERROR "拿不到任何 userns 限制接口: clone 不存在且 max_user_namespaces='${max_value}'"
                ;;
            *)
                if [ "${max_value}" -ge 1 ] && [ "${max_value}" -le 65536 ]; then
                    result=0
                fi
                ;;
        esac
    else
        [ "${clone_value}" = "0" ] && result=0
    fi

    printf 'object=unprivileged-userns expected=clone=0-or-max<=65536 actual_clone=%s actual_max=%s\n' \
        "${clone_value}" "${max_value}" >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "期望非特权 user namespace 被禁用 (clone=0) 或上限 ≤65536, 实测 clone='${clone_value}' max='${max_value}'" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
