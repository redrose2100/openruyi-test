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
# @Desc      :   Security test: https repos keep TLS certificate verification enabled (sslverify=1)
# @TC        :   TC-SEC-SC-08
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/supply/supply-chain/supply_chain_lib.sh"

EXECUTE_T=180
TEST_DIR="/tmp/security_supply_chain_08_sslverify"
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

    detail=""
    no_url=""
    bad=""
    https_count=0
    while read -r repo; do
        [ -n "${repo}" ] || continue
        value=$(supply_dump_get "${DUMP}" "${repo}" "sslverify")
        baseurl=$(supply_dump_get "${DUMP}" "${repo}" "baseurl")
        metalink=$(supply_dump_get "${DUMP}" "${repo}" "metalink")
        mirrorlist=$(supply_dump_get "${DUMP}" "${repo}" "mirrorlist")
        urls="${baseurl} ${metalink} ${mirrorlist}"
        detail="${detail}${repo}:sslverify=${value:-<缺省>} "
        # 只看走 https 的 repo：http 仓库没有 TLS 可言，sslverify 对它们不适用。
        if printf '%s' "${urls}" | grep -q 'https://'; then
            https_count=$((https_count + 1))
            case "${value}" in
            1 | True | true) ;;
            *) bad="${bad}${repo}(https 仓库的 sslverify=${value:-<缺省>}) " ;;
            esac
        elif [ -z "${urls// /}" ] || [ "${urls// /}" = "None" ]; then
            no_url="${no_url}${repo} "
        fi
    done <"${REPOS}"
    LOG_INFO "生效 sslverify 取值: ${detail}"
    LOG_INFO "走 https 的已启用 repo 数: ${https_count}; 取不到 URL 的: ${no_url:-无}"

    result=1
    detail2=""
    if [ "${https_count}" -gt 0 ] && [ -z "${bad}" ]; then
        result=0
        detail2="所有 https repo 的 sslverify 均为 1"
    elif [ "${https_count}" -eq 0 ]; then
        # 没有任何 https 仓库时，本检查点没有可断言的 TLS 面：按"环境不具备"处理，
        # 用 exit 255 明确标跳过，不混进通过率。
        LOG_WARN "skip_reason=no-https-repo"
        LOG_WARN "所有已启用 repo 的 URL 都不是 https（取值: ${detail}），TLS 校验无从断言"
        exit 255
    else
        detail2="存在 sslverify≠1 的 https repo: ${bad}"
    fi

    echo "object=https-repo.sslverify expected=all-1 actual='${detail}' bad='${bad}'" >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "期望所有 https repo 的生效 sslverify=1, 实测不合规: '${bad}', 全量取值: '${detail}'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
