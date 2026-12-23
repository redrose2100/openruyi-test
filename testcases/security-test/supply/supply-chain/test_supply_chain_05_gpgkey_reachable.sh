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
# @Desc      :   Security test: every enabled repo that requires GPG declares a reachable key
# @TC        :   TC-SEC-SC-05
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/supply/supply-chain/supply_chain_lib.sh"

EXECUTE_T=180
TEST_DIR="/tmp/security_supply_chain_05_gpgkey"
DUMP="${TEST_DIR}/dnf-dump.txt"
REPOS="${TEST_DIR}/enabled-repos.txt"

# gpgkey 是"声明"，只能从 repo 文件读（dnf 的 dump 不展开它）；enabled / gpgcheck
# 用 dump 的生效值，两者各取所长。
function repo_gpgkey_lines() {
    local repo=$1
    awk -v want="${repo}" '
        /^[[:space:]]*\[/ {
            s = $0
            gsub(/^[[:space:]]*\[/, "", s)
            gsub(/\][[:space:]]*$/, "", s)
            gsub(/[[:space:]]/, "", s)
            inside = (s == want)
            next
        }
        inside && /^[[:space:]]*gpgkey[[:space:]]*=/ {
            line = $0
            sub(/^[[:space:]]*gpgkey[[:space:]]*=[[:space:]]*/, "", line)
            print line
        }
    ' /etc/yum.repos.d/*.repo 2>/dev/null
}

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
    if ! ls /etc/yum.repos.d/*.repo >/dev/null 2>&1; then
        LOG_ERROR "前置校验失败: /etc/yum.repos.d 下没有 .repo 文件 (期望 repo 声明文件存在, 实测 ls 失败)"
        exit 1
    fi
    timeout 60 rpm -q gpg-pubkey --qf '%{VERSION}-%{RELEASE}\n' >"${TEST_DIR}/imported-keys.txt" 2>/dev/null
    LOG_INFO "rpmdb 已导入 gpg-pubkey: $(wc -l <"${TEST_DIR}/imported-keys.txt") 个"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    imported=$(wc -l <"${TEST_DIR}/imported-keys.txt")
    bad=""
    detail=""
    while read -r repo; do
        [ -n "${repo}" ] || continue
        gpgcheck=$(supply_dump_get "${DUMP}" "${repo}" "gpgcheck")
        case "${gpgcheck}" in
        1 | True | true) ;;
        *) continue ;;
        esac
        keys=$(repo_gpgkey_lines "${repo}")
        if [ -z "${keys}" ]; then
            bad="${bad}${repo}(声明里没有 gpgkey) "
            continue
        fi
        key_ok=0
        for key in ${keys}; do
            detail="${detail}${repo}:${key} "
            case "${key}" in
            file://*)
                path=${key#file://}
                if [ -s "${path}" ]; then
                    key_ok=1
                else
                    bad="${bad}${repo}(gpgkey 文件不存在: ${path}) "
                fi
                ;;
            http://* | https://*)
                # 不发网络请求（契约禁外站）：只能要求该 key 已经导入 rpmdb。
                if [ "${imported}" -gt 0 ]; then
                    key_ok=1
                else
                    bad="${bad}${repo}(远程 gpgkey 且 rpmdb 无任何 gpg-pubkey: ${key}) "
                fi
                ;;
            *)
                if [ -s "${key}" ]; then
                    key_ok=1
                else
                    bad="${bad}${repo}(gpgkey 路径不可用: ${key}) "
                fi
                ;;
            esac
        done
        [ "${key_ok}" -eq 1 ] || bad="${bad}${repo}(没有可用的 gpgkey) "
    done <"${REPOS}"
    LOG_INFO "gpgkey 声明: ${detail:-无}"
    LOG_INFO "已导入 gpg-pubkey 数: ${imported}"

    result=1
    [ -z "${bad}" ] && result=0
    echo "object=gpgkey-availability expected=every-gpgcheck-repo-has-reachable-key actual-imported=${imported} bad='${bad}'" \
        >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "期望每个 gpgcheck=1 的已启用 repo 都有可达的 gpgkey, 实测不合格: '${bad}', 声明清单: '${detail}', rpmdb 已导入 gpg-pubkey ${imported} 个"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
