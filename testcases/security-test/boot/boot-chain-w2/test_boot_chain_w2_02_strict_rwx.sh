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
# @Desc      :   Security test: the kernel enforces W^X on kernel and module memory (STRICT_KERNEL_RWX + STRICT_MODULE_RWX)
# @TC        :   TC-SEC-BCW2-02
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/boot/boot-chain-w2/boot_chain_w2_lib.sh"

EXECUTE_T=90
TEST_DIR="/tmp/sec_boot_chain_w2_02_strict_rwx"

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

    kernel_rwx=$(bcw2_config_get CONFIG_STRICT_KERNEL_RWX)
    module_rwx=$(bcw2_config_get CONFIG_STRICT_MODULE_RWX)
    LOG_INFO "CONFIG_STRICT_KERNEL_RWX='${kernel_rwx:-<unset>}' CONFIG_STRICT_MODULE_RWX='${module_rwx:-<unset>}'"

    result=1
    if [ "${kernel_rwx}" = "y" ] && [ "${module_rwx}" = "y" ]; then
        result=0
    fi
    printf 'object=kernel-w^x expected=STRICT_KERNEL_RWX=y+STRICT_MODULE_RWX=y actual_kernel=%s actual_module=%s\n' \
        "${kernel_rwx:-unset}" "${module_rwx:-unset}" >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "期望 ${BCW2_CONFIG_FILE} 里 CONFIG_STRICT_KERNEL_RWX=y 且 CONFIG_STRICT_MODULE_RWX=y, 实测 kernel='${kernel_rwx:-<unset>}' module='${module_rwx:-<unset>}'" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
