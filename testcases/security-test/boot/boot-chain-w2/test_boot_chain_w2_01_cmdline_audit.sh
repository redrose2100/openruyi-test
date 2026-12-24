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
# @Desc      :   Security test: the running kernel command line does not disable auditing (no audit=0)
# @TC        :   TC-SEC-BCW2-01
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/boot/boot-chain-w2/boot_chain_w2_lib.sh"

EXECUTE_T=90
TEST_DIR="/tmp/sec_boot_chain_w2_01_cmdline_audit"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    if ! timeout 10 cat /proc/cmdline >"${TEST_DIR}/cmdline" 2>"${TEST_DIR}/cmdline.err"; then
        LOG_ERROR "前置缺失: /proc/cmdline 不可读; stderr: $(tr '\n' ' ' <"${TEST_DIR}/cmdline.err" | head -c 300)"
        exit 1
    fi
    cmdline=$(tr '\n' ' ' <"${TEST_DIR}/cmdline")
    LOG_INFO "cmdline=${cmdline}"

    audit_tokens=$(printf '%s\n' "${cmdline}" | tr ' ' '\n' | grep -E '^audit=' | tr '\n' ' ')
    LOG_INFO "cmdline 中的 audit= 参数: '${audit_tokens:-<none>}'"

    result=1
    case " ${audit_tokens} " in
        *' audit=0 '*) LOG_ERROR "cmdline 显式关闭审计 (audit=0): '${audit_tokens}'" ;;
        *)
            # 正对照：cmdline 必须非空，空内容不能证明"没有 audit=0"。
            if [ -n "${cmdline}" ]; then
                result=0
            fi
            ;;
    esac

    printf 'object=kernel-cmdline-audit expected=no-audit=0 actual_cmdline=%s actual_audit=%s\n' \
        "${cmdline}" "${audit_tokens:-none}" >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "期望内核 cmdline 不含 audit=0 (审计不能被引导参数关闭), 实测 cmdline='${cmdline}', audit 参数='${audit_tokens:-<none>}'" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
