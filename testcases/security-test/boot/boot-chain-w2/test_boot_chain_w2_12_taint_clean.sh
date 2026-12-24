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
# @Desc      :   Security test: the running kernel is not tainted (no out-of-tree/unsigned/forced module loaded)
# @TC        :   TC-SEC-BCW2-12
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/boot/boot-chain-w2/boot_chain_w2_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/sec_boot_chain_w2_12_taint"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    tainted=$(bcw2_taint_flags)
    LOG_INFO "kernel tainted='${tainted}'"
    case "${tainted}" in
        '' | *[!0-9]*)
            LOG_ERROR "前置缺失: /proc/sys/kernel/tainted 不可读或非数字 (实测 '${tainted}')"
            exit 1
            ;;
    esac

    result=1
    if [ "${tainted}" -eq 0 ]; then
        result=0
    fi
    printf 'object=kernel-taint expected=0 actual=%s\n' "${tainted}" >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "期望内核 taint 标志为 0 (无树外/未签名/强制加载模块), 实测 '${tainted}'; 已加载模块: $(bcw2_loaded_modules | tr '\n' ' ' | head -c 300)" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
