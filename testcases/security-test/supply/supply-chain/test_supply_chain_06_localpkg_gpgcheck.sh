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
# @Date      :   2026-12-23
# @License   :   Mulan PSL v2
# @Desc      :   Security test: localpkg_gpgcheck effective value is known and no layer is silently off
# @TC        :   TC-SEC-SC-06
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/supply/supply-chain/supply_chain_lib.sh"

EXECUTE_T=180
TEST_DIR="/tmp/security_supply_chain_06_localpkg"
DUMP="${TEST_DIR}/dnf-dump.txt"
REPOS="${TEST_DIR}/enabled-repos.txt"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    supply_require_rpm
    supply_dnf_dump "${DUMP}"
    supply_enabled_repos "${DUMP}" >"${REPOS}"
    if [ ! -s "${REPOS}" ]; then
        LOG_ERROR "前置校验失败: 没有任何已启用的 repo (期望 enabled=1 的 section 至少 1 个, 实测 0)"
        exit 1
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    value=$(supply_dump_get "${DUMP}" "main" "localpkg_gpgcheck")
    LOG_INFO "生效 localpkg_gpgcheck: '${value:-<未出现>}'"

    result=1
    detail=""
    case "${value}" in
    1 | True | true)
        # 本地包校验开着：这是最强形态，直接通过。
        result=0
        detail="localpkg_gpgcheck=1, 本地 rpm 文件安装时强制校验签名"
        ;;
    0 | False | false)
        # 缺省 0 在 dnf 世界里是常态，但必须确认"包级校验层没有同时关掉"，
        # 否则本地包将完全绕过签名校验。取值本身要写进报告，不能静默。
        gpg_bad=""
        while read -r repo; do
            [ -n "${repo}" ] || continue
            gpg=$(supply_dump_get "${DUMP}" "${repo}" "gpgcheck")
            case "${gpg}" in
            1 | True | true) ;;
            *) gpg_bad="${gpg_bad}${repo}=${gpg:-<缺省>} " ;;
            esac
        done <"${REPOS}"
        if [ -z "${gpg_bad}" ]; then
            result=0
            detail="localpkg_gpgcheck=0(缺省), 但所有 repo 的 gpgcheck=1, 包级校验层仍在; 报告需写明该取值"
        else
            detail="localpkg_gpgcheck=0 且存在 gpgcheck≠1 的 repo: ${gpg_bad}"
        fi
        ;;
    "")
        detail="dnf 生效配置里取不到 localpkg_gpgcheck（预期 main 段有该键）"
        ;;
    *)
        detail="localpkg_gpgcheck 取值不可识别: '${value}'"
        ;;
    esac

    echo "object=dnf-localpkg_gpgcheck expected=known-value actual='${value}' detail='${detail}'" \
        >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "localpkg_gpgcheck 期望取值可判定(1 通过; 0 时要求所有 repo gpgcheck=1), 实测 '${value}' 判定='${detail}'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
