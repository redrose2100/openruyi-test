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
# @Desc      :   Security test: SysRq is not fully enabled (kernel.sysrq != 1), so console users cannot trigger every magic command
# @TC        :   TC-SEC-BCW2-19
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/boot/boot-chain-w2/boot_chain_w2_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/sec_boot_chain_w2_19_sysrq"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    if [ ! -r /proc/sys/kernel/sysrq ]; then
        LOG_ERROR "前置缺失: /proc/sys/kernel/sysrq 不可读 (期望 sysctl 接口存在)"
        exit 1
    fi
    value=$(timeout 10 cat /proc/sys/kernel/sysrq 2>/dev/null | tr -d '[:space:]')
    LOG_INFO "kernel.sysrq='${value}'"
    case "${value}" in
        '' | *[!0-9]*)
            LOG_ERROR "kernel.sysrq 取值不可解析: '${value}'"
            exit 1
            ;;
    esac

    result=1
    if [ "${value}" -ne 1 ]; then
        result=0
    fi
    printf 'object=kernel-sysrq expected=not-1(full-access) actual=%s\n' "${value}" >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "期望 kernel.sysrq != 1 (1 表示放开全部 SysRq 功能), 实测 '${value}'" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
