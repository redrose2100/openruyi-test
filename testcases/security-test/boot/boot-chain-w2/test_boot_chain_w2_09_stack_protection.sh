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
# @Desc      :   Security test: stack canaries wrap the kernel stack (STACKPROTECTOR_STRONG + VMAP_STACK)
# @TC        :   TC-SEC-BCW2-09
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/boot/boot-chain-w2/boot_chain_w2_lib.sh"

EXECUTE_T=90
TEST_DIR="/tmp/sec_boot_chain_w2_09_stack"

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

    canary=$(bcw2_config_get CONFIG_STACKPROTECTOR_STRONG)
    vmap=$(bcw2_config_get CONFIG_VMAP_STACK)
    LOG_INFO "STACKPROTECTOR_STRONG='${canary:-<unset>}' VMAP_STACK='${vmap:-<unset>}'"

    result=1
    if [ "${canary}" = "y" ] && [ "${vmap}" = "y" ]; then
        result=0
    fi
    printf 'object=kernel-stack-protection expected=STACKPROTECTOR_STRONG=y+VMAP_STACK=y actual_canary=%s actual_vmap=%s\n' \
        "${canary:-unset}" "${vmap:-unset}" >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "期望 CONFIG_STACKPROTECTOR_STRONG=y 且 CONFIG_VMAP_STACK=y, 实测 canary='${canary:-<unset>}' vmap='${vmap:-<unset>}'" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
