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
# @Desc      :   Security test: IMA is built into the kernel and its default measurement hash is SHA-256 or stronger
# @TC        :   TC-SEC-BCW2-15
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/boot/boot-chain-w2/boot_chain_w2_lib.sh"

EXECUTE_T=90
TEST_DIR="/tmp/sec_boot_chain_w2_15_ima_config"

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

    ima=$(bcw2_config_get CONFIG_IMA)
    hash=$(bcw2_config_get CONFIG_IMA_DEFAULT_HASH)
    LOG_INFO "CONFIG_IMA='${ima:-<unset>}' CONFIG_IMA_DEFAULT_HASH='${hash:-<unset>}'"

    result=1
    case "${hash}" in
        sha256 | sha384 | sha512) [ "${ima}" = "y" ] && result=0 ;;
    esac
    printf 'object=ima-kernel-support expected=IMA=y+hash-sha256+ actual_ima=%s actual_hash=%s\n' \
        "${ima:-unset}" "${hash:-unset}" >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "期望 CONFIG_IMA=y 且 CONFIG_IMA_DEFAULT_HASH 为 SHA256+, 实测 IMA='${ima:-<unset>}' hash='${hash:-<unset>}' (来源 ${BCW2_CONFIG_FILE})" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
