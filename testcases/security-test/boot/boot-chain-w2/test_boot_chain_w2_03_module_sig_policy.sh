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
# @Desc      :   Security test: module signature support is compiled in AND forced (MODULE_SIG + MODULE_SIG_FORCE)
# @TC        :   TC-SEC-BCW2-03
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/boot/boot-chain-w2/boot_chain_w2_lib.sh"

EXECUTE_T=90
TEST_DIR="/tmp/sec_boot_chain_w2_03_module_sig"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    bcw2_require_config
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    sig=$(bcw2_config_get CONFIG_MODULE_SIG)
    force=$(bcw2_config_get CONFIG_MODULE_SIG_FORCE)
    all=$(bcw2_config_get CONFIG_MODULE_SIG_ALL)
    LOG_INFO "MODULE_SIG='${sig:-<unset>}' MODULE_SIG_FORCE='${force:-<unset>}' MODULE_SIG_ALL='${all:-<unset>}'"

    result=1
    if [ "${sig}" = "y" ] && [ "${force}" = "y" ]; then
        result=0
    fi
    printf 'object=module-signature-policy expected=SIG=y+FORCE=y actual_sig=%s actual_force=%s actual_all=%s\n' \
        "${sig:-unset}" "${force:-unset}" "${all:-unset}" >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "期望 ${BCW2_CONFIG_FILE} 里 CONFIG_MODULE_SIG=y 且 CONFIG_MODULE_SIG_FORCE=y (未签名模块必须被拒), 实测 SIG='${sig:-<unset>}' FORCE='${force:-<unset>}' ALL='${all:-<unset>}'" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
