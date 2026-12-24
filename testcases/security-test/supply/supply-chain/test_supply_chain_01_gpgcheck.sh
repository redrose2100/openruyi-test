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
# @Desc      :   Security test: every enabled repo has gpgcheck=1 in its effective config
# @TC        :   TC-SEC-SC-01
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/supply/supply-chain/supply_chain_lib.sh"

EXECUTE_T=180
TEST_DIR="/tmp/security_supply_chain_01_gpgcheck"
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
        LOG_ERROR "前置校验失败: 没有任何已启用的 repo (期望 dnf 生效配置(配置文件解析)中 enabled=1 的 section 至少 1 个, 实测 0); repo 清单: $(supply_dump_sections "${DUMP}" | tr '\n' ' '); 扫到的配置文件: $(tr '\n' ' ' <"${DUMP}.sources" 2>/dev/null | head -c 600)"
        exit 1
    fi
    LOG_INFO "已启用 repo 共 $(wc -l <"${REPOS}") 个: $(tr '\n' ' ' <"${REPOS}")"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    # 只看 dnf 的生效值（config-manager --dump 给的是继承 [main] 之后的最终取值），
    # 不去 grep /etc/yum.repos.d/*.repo 里某一行——repo 可以只写一半参数而继承 main。
    bad=""
    detail=""
    while read -r repo; do
        [ -n "${repo}" ] || continue
        value=$(supply_dump_get "${DUMP}" "${repo}" "gpgcheck")
        detail="${detail}${repo}=${value:-<缺省>} "
        case "${value}" in
        1 | True | true) ;;
        *)
            bad="${bad}${repo}=${value:-<缺省>} "
            ;;
        esac
    done <"${REPOS}"
    LOG_INFO "生效 gpgcheck 取值: ${detail}"

    result=1
    [ -z "${bad}" ] && result=0
    echo "object=enabled-repos.gpgcheck expected=all-1 actual='${detail}' bad='${bad}'" >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "期望所有已启用 repo 的生效 gpgcheck=1, 实测不合规: '${bad}', 全量取值: '${detail}'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
