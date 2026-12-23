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
# @Desc      :   Security test: repo_gpgcheck effective value is readable; enabled metadata check has its signature on disk
# @TC        :   TC-SEC-SC-02
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/supply/supply-chain/supply_chain_lib.sh"

EXECUTE_T=240
TEST_DIR="/tmp/security_supply_chain_02_repo_gpgcheck"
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
    LOG_INFO "已启用 repo 共 $(wc -l <"${REPOS}") 个"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    # 口径：repo_gpgcheck 缺省 0 属发行版现状，算通过，但取值必须写进日志与
    # evidence；开启（=1）的 repo 则必须真的带着元数据签名文件，否则"开了却没签"
    # 是假开启，这里判红。
    detail=""
    bad=""
    signed_count=0
    while read -r repo; do
        [ -n "${repo}" ] || continue
        value=$(supply_dump_get "${DUMP}" "${repo}" "repo_gpgcheck")
        detail="${detail}${repo}=${value:-<缺省0>} "
        case "${value}" in
        1 | True | true)
            signed_count=$((signed_count + 1))
            # 缓存里的元数据签名文件：/var/cache/dnf/<repoid>-*/repodata/repomd.xml.asc
            asc=$(ls /var/cache/dnf/"${repo}"-*/repodata/repomd.xml.asc 2>/dev/null | head -n 1)
            if [ -z "${asc}" ] || [ ! -s "${asc}" ]; then
                bad="${bad}${repo}(repo_gpgcheck=1 但无 repomd.xml.asc) "
            fi
            ;;
        0 | False | false | "")
            # 允许缺省 0，但要求包级校验（gpgcheck）仍然开着，避免"两层都不校验"。
            pkg_check=$(supply_dump_get "${DUMP}" "${repo}" "gpgcheck")
            case "${pkg_check}" in
            1 | True | true) ;;
            *) bad="${bad}${repo}(repo_gpgcheck=0 且 gpgcheck=${pkg_check:-<缺省>}) " ;;
            esac
            ;;
        *)
            bad="${bad}${repo}(repo_gpgcheck 取值不可识别: '${value}') "
            ;;
        esac
    done <"${REPOS}"
    LOG_INFO "生效 repo_gpgcheck 取值: ${detail}"
    LOG_INFO "其中开启元数据校验的 repo 数: ${signed_count}"
    if [ "${signed_count}" -eq 0 ]; then
        LOG_WARN "本机所有 repo 的 repo_gpgcheck 均为 0（缺省值），报告需写明该取值；此时包级 gpgcheck 是唯一校验层"
    fi

    result=1
    [ -z "${bad}" ] && result=0
    echo "object=repo_gpgcheck expected=readable(0-allowed,1-must-have-asc) actual='${detail}' signed=${signed_count} bad='${bad}'" \
        >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "repo_gpgcheck 期望取值可读且开启时必须带 repomd.xml.asc, 实测不合规: '${bad}', 全量取值: '${detail}', 开启数=${signed_count}"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
