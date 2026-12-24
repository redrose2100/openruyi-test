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
# @Desc      :   Security test: every currently loaded kernel module is signed by a known signer (modinfo signer non-empty)
# @TC        :   TC-SEC-BCW2-11
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/boot/boot-chain-w2/boot_chain_w2_lib.sh"

EXECUTE_T=180
TEST_DIR="/tmp/sec_boot_chain_w2_11_module_signed"
MODS="${TEST_DIR}/modules.txt"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    if ! command -v modinfo >/dev/null 2>&1; then
        install_rc=0
        (DNF_INSTALL "kmod") || install_rc=$?
        LOG_INFO "DNF_INSTALL kmod rc=${install_rc}"
    fi
    if ! command -v modinfo >/dev/null 2>&1; then
        LOG_ERROR "前置缺失: modinfo 不可用 (期望 kmod 提供, 实测 command -v modinfo 为空); dnf list --available kmod 原文: $(timeout 120 dnf list --available kmod 2>&1 | tr '\n' ' ' | head -c 400)"
        exit 1
    fi
    bcw2_loaded_modules >"${MODS}"
    LOG_INFO "已加载模块 $(grep -c . "${MODS}" 2>/dev/null || true) 个"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    total=$(grep -c . "${MODS}" 2>/dev/null || true)
    unsigned=""
    detail=""
    while read -r mod; do
        [ -n "${mod}" ] || continue
        signer=$(timeout 30 modinfo -F signer "${mod}" 2>/dev/null | tr -d '[:space:]')
        detail="${detail}${mod}=${signer:-<none>} "
        if [ -z "${signer}" ]; then
            unsigned="${unsigned}${mod} "
        fi
    done <"${MODS}"

    LOG_INFO "模块签名明细(前 20): $(printf '%s' "${detail}" | cut -c1-600); 未签名: ${unsigned:-<none>}"

    result=1
    # 正对照：0 个模块时"全部签名"无意义（模块全内建或 lsmod 口径失效），判红。
    if [ "${total}" -ge 1 ] && [ -z "${unsigned}" ]; then
        result=0
    fi
    printf 'object=loaded-module-signature expected=all-signed actual_total=%s unsigned=%s\n' \
        "${total}" "${unsigned:-none}" >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "期望已加载的 ${total} 个模块全部有签名者, 实测未签名: '${unsigned:-<none>}'" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
