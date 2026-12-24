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
# @Desc      :   Security test: unprivileged dmesg reads are denied by the kernel build (SECURITY_DMESG_RESTRICT=y)
# @TC        :   TC-SEC-BCW2-10
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/boot/boot-chain-w2/boot_chain_w2_lib.sh"

EXECUTE_T=90
TEST_DIR="/tmp/sec_boot_chain_w2_10_dmesg_restrict"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    bcw2_require_config
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    build=$(bcw2_config_get CONFIG_SECURITY_DMESG_RESTRICT)
    runtime=$(timeout 10 cat /proc/sys/kernel/dmesg_restrict 2>/dev/null | tr -d '[:space:]')
    LOG_INFO "运行期 dmesg_restrict='${runtime:-<unreadable>}'; config CONFIG_SECURITY_DMESG_RESTRICT='${build:-<unset>}'"

    result=1
    expected="runtime dmesg_restrict=1"
    if [ "${runtime}" = "1" ]; then
        # 生效值优先：运行期已限制，不要求 config 可读。
        state="runtime-restricted"
        result=0
    elif [ "${runtime}" = "0" ]; then
        state="runtime-open"
    elif [ "${BCW2_CONFIG_AVAILABLE}" -eq 1 ]; then
        # sysctl 读不到但能看到构建配置：仍按红处理（无法证明生效值）。
        state="runtime-unreadable-build-${build:-unset}"
    else
        bcw2_skip_without_config
    fi
    printf 'object=dmesg-restrict expected=%s actual_state=%s actual_runtime=%s actual_build=%s\n' \
        "${expected}" "${state:-unknown}" "${runtime:-unreadable}" "${build:-unset}" >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "期望 ${expected}, 实测 state='${state:-unknown}' runtime='${runtime:-<unreadable>}' build='${build:-<unset>}'" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
