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
# @Desc      :   Security test: every enabled repo fetches metadata over https (or a local file:// path), never plain http
# @TC        :   TC-SEC-SCW2-01
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/supply/supply-chain-w2/supply_chain_w2_lib.sh"

EXECUTE_T=180
TEST_DIR="/tmp/sec_supply_chain_w2_01_repo_tls"
DUMP="${TEST_DIR}/dnf-dump.txt"
REPOS="${TEST_DIR}/enabled-repos.txt"
URLS="${TEST_DIR}/repo-urls.txt"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    scw2_require_rpm
    supply_dnf_dump "${DUMP}"
    supply_enabled_repos "${DUMP}" >"${REPOS}"
    if [ ! -s "${REPOS}" ]; then
        LOG_ERROR "前置缺失: 没有已启用的 repo (期望 dnf 生效配置里 enabled=1 的 section ≥1, 实测 0); sections: $(supply_dump_sections "${DUMP}" | tr '\n' ' '); 扫到的配置文件: $(tr '\n' ' ' <"${DUMP}.sources" 2>/dev/null | head -c 600)"
        exit 1
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    : >"${URLS}"
    while read -r repo; do
        [ -n "${repo}" ] || continue
        for key in baseurl metalink mirrorlist; do
            value=$(supply_dump_get "${DUMP}" "${repo}" "${key}")
            [ -n "${value}" ] || continue
            printf '%s|%s|%s\n' "${repo}" "${key}" "${value}" >>"${URLS}"
        done
    done <"${REPOS}"

    total=$(grep -c . "${URLS}")
    LOG_INFO "已启用 repo 的抓取地址 ${total} 条: $(head -n 20 "${URLS}" | tr '\n' ' ')"

    # 正对照：必须真的读到地址，0 条说明解析口径失效而不是"全都合规"。
    insecure=""
    secure_count=0
    while IFS='|' read -r repo key value; do
        [ -n "${value}" ] || continue
        # 一个键可能给多个地址（逗号/空白分隔），逐个判。
        for one in $(printf '%s' "${value}" | tr ',' ' '); do
            case "${one}" in
                https://*|file://*) secure_count=$((secure_count + 1)) ;;
                *) insecure="${insecure}${repo}.${key}=${one} " ;;
            esac
        done
    done <"${URLS}"

    LOG_INFO "合规地址 ${secure_count} 个; 不合规 '${insecure:-<none>}'"

    result=1
    if [ "${total}" -ge 1 ] && [ "${secure_count}" -ge 1 ] && [ -z "${insecure}" ]; then
        result=0
    fi
    printf 'object=enabled-repo.transport expected=https/file only actual_total=%s secure=%s insecure=%s\n' \
        "${total}" "${secure_count}" "${insecure:-none}" >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "期望每个已启用 repo 的 baseurl/metalink/mirrorlist 只用 https 或 file://, 实测地址 ${total} 条(合规 ${secure_count}), 明文/未知协议: '${insecure:-<none>}'" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
