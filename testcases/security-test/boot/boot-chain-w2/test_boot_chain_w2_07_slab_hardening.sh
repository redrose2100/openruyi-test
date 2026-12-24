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
# @Desc      :   Security test: the slab allocator randomises and hardens freelists (SLAB_FREELIST_RANDOM + SLAB_FREELIST_HARDENED)
# @TC        :   TC-SEC-BCW2-07
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/boot/boot-chain-w2/boot_chain_w2_lib.sh"

EXECUTE_T=90
TEST_DIR="/tmp/sec_boot_chain_w2_07_slab"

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

    random=$(bcw2_config_get CONFIG_SLAB_FREELIST_RANDOM)
    hardened=$(bcw2_config_get CONFIG_SLAB_FREELIST_HARDENED)
    LOG_INFO "SLAB_FREELIST_RANDOM='${random:-<unset>}' SLAB_FREELIST_HARDENED='${hardened:-<unset>}'"

    result=1
    if [ "${random}" = "y" ] && [ "${hardened}" = "y" ]; then
        result=0
    fi
    printf 'object=slab-freelist-hardening expected=RANDOM=y+HARDENED=y actual_random=%s actual_hardened=%s\n' \
        "${random:-unset}" "${hardened:-unset}" >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "期望 CONFIG_SLAB_FREELIST_RANDOM=y 且 CONFIG_SLAB_FREELIST_HARDENED=y, 实测 random='${random:-<unset>}' hardened='${hardened:-<unset>}'" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
