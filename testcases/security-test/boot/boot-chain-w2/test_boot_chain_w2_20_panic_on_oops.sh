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
# @Desc      :   Security test: an oops panics the kernel instead of continuing in a corrupted state (kernel.panic_on_oops=1)
# @TC        :   TC-SEC-BCW2-20
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/boot/boot-chain-w2/boot_chain_w2_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/sec_boot_chain_w2_20_panic_on_oops"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    if [ ! -r /proc/sys/kernel/panic_on_oops ]; then
        LOG_ERROR "前置缺失: /proc/sys/kernel/panic_on_oops 不可读 (期望 sysctl 接口存在)"
        exit 1
    fi
    value=$(timeout 10 cat /proc/sys/kernel/panic_on_oops 2>/dev/null | tr -d '[:space:]')
    LOG_INFO "kernel.panic_on_oops='${value}'"

    result=1
    if [ "${value}" = "1" ]; then
        result=0
    fi
    printf 'object=panic-on-oops expected=1 actual=%s\n' "${value:-<unreadable>}" >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "期望 kernel.panic_on_oops=1 (oops 后必须 panic, 不带着损坏状态继续跑), 实测 '${value:-<unreadable>}'" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
