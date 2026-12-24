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
    sig_enforce_file="/sys/module/module/parameters/sig_enforce"
    runtime=""
    [ -r "${sig_enforce_file}" ] && runtime=$(timeout 10 tr -d '\000\r\n' <"${sig_enforce_file}" 2>/dev/null)
    runtime_upper=$(printf '%s' "${runtime}" | tr '[:lower:]' '[:upper:]')
    LOG_INFO "运行期 sig_enforce='${runtime:-<absent>}' (${sig_enforce_file}); config SIG='${sig:-<unset>}' FORCE='${force:-<unset>}' ALL='${all:-<unset>}'"

    result=1
    if [ -n "${runtime}" ]; then
        # 运行期开关是最强证据：Y/1 表示未签名模块已被拒。
        expected="sig_enforce in {Y,1}"
        case "${runtime_upper}" in
            Y | 1) state="runtime-forced"; result=0 ;;
            N | 0) state="runtime-not-forced" ;;
            *) state="runtime-unparsed" ;;
        esac
    elif [ "${BCW2_CONFIG_AVAILABLE}" -eq 1 ]; then
        expected="CONFIG_MODULE_SIG=y+CONFIG_MODULE_SIG_FORCE=y"
        state="config-only"
        if [ "${sig}" = "y" ] && [ "${force}" = "y" ]; then
            result=0
        fi
    else
        # 无运行期开关、也无 config：本镜像结构性无法构造该判定。
        bcw2_skip_without_config
    fi
    printf 'object=module-signature-policy expected=%s actual_state=%s runtime=%s sig=%s force=%s all=%s\n' \
        "${expected}" "${state:-unknown}" "${runtime:-absent}" "${sig:-unset}" "${force:-unset}" "${all:-unset}" >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "期望未签名模块被拒 (${expected}), 实测 state='${state:-unknown}' runtime sig_enforce='${runtime:-<absent>}' config SIG='${sig:-<unset>}' FORCE='${force:-<unset>}' ALL='${all:-<unset>}'" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
