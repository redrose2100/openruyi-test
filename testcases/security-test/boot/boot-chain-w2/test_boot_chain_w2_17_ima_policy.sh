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
# @Desc      :   Security test: an IMA policy is actually configured (kernel cmdline ima_policy=, /etc/ima/ima-policy, or the securityfs policy)
# @TC        :   TC-SEC-BCW2-17
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/boot/boot-chain-w2/boot_chain_w2_lib.sh"

EXECUTE_T=90
TEST_DIR="/tmp/sec_boot_chain_w2_17_ima_policy"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    cmdline_policy=$(timeout 10 cat /proc/cmdline 2>/dev/null | tr ' ' '\n' | grep '^ima_policy=' | head -n 1)
    etc_size=0
    if [ -f /etc/ima/ima-policy ]; then
        etc_size=$(timeout 10 stat -c '%s' /etc/ima/ima-policy 2>/dev/null)
    fi
    fs_policy=""
    if [ -r /sys/kernel/security/ima/policy ]; then
        fs_policy=$(timeout 10 cat /sys/kernel/security/ima/policy 2>/dev/null | head -n 5 | tr '\n' '|')
    fi
    LOG_INFO "cmdline '${cmdline_policy:-<none>}', /etc/ima/ima-policy size=${etc_size:-0}, securityfs policy='${fs_policy:-<empty>}'"

    configured=1
    if [ -n "${cmdline_policy}" ]; then
        configured=0
    fi
    case "${etc_size}" in
        '' | *[!0-9]*) ;;
        *) [ "${etc_size}" -gt 0 ] && configured=0 ;;
    esac
    if [ -n "${fs_policy}" ]; then
        configured=0
    fi

    result=1
    [ "${configured}" -eq 0 ] && result=0
    printf 'object=ima-policy expected=configured-via-cmdline|/etc|securityfs actual_cmdline=%s etc_size=%s fs_policy=%s\n' \
        "${cmdline_policy:-none}" "${etc_size:-0}" "${fs_policy:-empty}" >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "期望存在生效的 IMA 策略 (cmdline ima_policy=、/etc/ima/ima-policy 非空、securityfs policy 之一), 实测 cmdline='${cmdline_policy:-<none>}' etc_size='${etc_size:-0}' fs_policy='${fs_policy:-<empty>}'" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
