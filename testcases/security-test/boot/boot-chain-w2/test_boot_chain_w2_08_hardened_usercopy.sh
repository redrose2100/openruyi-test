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
# @Desc      :   Security test: usercopy bounds checks and FORTIFY_SOURCE are compiled into the kernel (HARDENED_USERCOPY + FORTIFY_SOURCE)
# @TC        :   TC-SEC-BCW2-08
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/boot/boot-chain-w2/boot_chain_w2_lib.sh"

EXECUTE_T=90
TEST_DIR="/tmp/sec_boot_chain_w2_08_usercopy"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    bcw2_require_config
    bcw2_skip_without_config
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    usercopy=$(bcw2_config_get CONFIG_HARDENED_USERCOPY)
    fortify=$(bcw2_config_get CONFIG_FORTIFY_SOURCE)
    LOG_INFO "HARDENED_USERCOPY='${usercopy:-<unset>}' FORTIFY_SOURCE='${fortify:-<unset>}'"

    result=1
    if [ "${usercopy}" = "y" ] && [ "${fortify}" = "y" ]; then
        result=0
    fi
    printf 'object=kernel-memory-bounds expected=HARDENED_USERCOPY=y+FORTIFY_SOURCE=y actual_usercopy=%s actual_fortify=%s\n' \
        "${usercopy:-unset}" "${fortify:-unset}" >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "期望 CONFIG_HARDENED_USERCOPY=y 且 CONFIG_FORTIFY_SOURCE=y, 实测 usercopy='${usercopy:-<unset>}' fortify='${fortify:-<unset>}'" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
