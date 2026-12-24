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
# @Desc      :   Security test: the kernel image is position-independent at boot (CONFIG_RANDOMIZE_BASE=y)
# @TC        :   TC-SEC-BCW2-05
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/boot/boot-chain-w2/boot_chain_w2_lib.sh"

EXECUTE_T=90
TEST_DIR="/tmp/sec_boot_chain_w2_05_randomize_base"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    bcw2_require_config
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    kaslr=$(bcw2_config_get CONFIG_RANDOMIZE_BASE)
    cmdline=$(timeout 10 cat /proc/cmdline 2>/dev/null | tr '\n' ' ')
    LOG_INFO "CONFIG_RANDOMIZE_BASE='${kaslr:-<unset>}' cmdline='${cmdline}'"

    result=1
    expected="no-nokaslr + CONFIG_RANDOMIZE_BASE=y"
    case " ${cmdline} " in
        *' nokaslr '*)
            # 运行期证据本身足以判红，不依赖 config。
            state="cmdline-nokaslr"
            LOG_ERROR "cmdline 含 nokaslr, 内核基址被固定"
            ;;
        *)
            if [ "${BCW2_CONFIG_AVAILABLE}" -eq 1 ]; then
                state="config-only"
                [ "${kaslr}" = "y" ] && result=0
            else
                # cmdline 只能证明"没有显式关闭"，不能证明 KASLR 编入内核。
                bcw2_skip_without_config
            fi
            ;;
    esac
    printf 'object=kernel-kaslr expected=%s actual_state=%s config=%s cmdline=%s\n' \
        "${expected}" "${state:-unknown}" "${kaslr:-unset}" "${cmdline}" >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "期望 ${expected}, 实测 state='${state:-unknown}' config='${kaslr:-<unset>}' cmdline='${cmdline}'" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
