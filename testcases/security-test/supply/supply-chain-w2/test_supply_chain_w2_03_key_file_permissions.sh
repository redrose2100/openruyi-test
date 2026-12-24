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
# @Desc      :   Security test: every repo signing key file is root-owned and not writable by group/world, so a local user cannot swap the trust anchor
# @TC        :   TC-SEC-SCW2-03
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/supply/supply-chain-w2/supply_chain_w2_lib.sh"

EXECUTE_T=120
TEST_DIR="/tmp/sec_supply_chain_w2_03_key_file_perm"
DUMP="${TEST_DIR}/dnf-dump.txt"
KEYS="${TEST_DIR}/keys.txt"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    scw2_require_rpm
    supply_dnf_dump "${DUMP}"
    # 信任锚有两个来源：repo 里 gpgkey=file://... 声明的，以及 cups 之外的常规目录。
    # 两者取并集，避免只看声明漏掉机器上实际存在的 key 文件。
    {
        grep -oE 'file:///etc/pki/rpm-gpg/[^[:space:],]+' "${DUMP}" 2>/dev/null | sed 's|^file://||'
        find /etc/pki/rpm-gpg -maxdepth 1 -type f 2>/dev/null
    } | sort -u >"${KEYS}"
    LOG_INFO "key 文件 $(grep -c . "${KEYS}" 2>/dev/null || true) 个: $(tr '\n' ' ' <"${KEYS}")"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    total=$(grep -c . "${KEYS}" 2>/dev/null || true)
    bad=""
    detail=""
    while IFS= read -r f; do
        [ -n "${f}" ] || continue
        if [ ! -f "${f}" ]; then
            bad="${bad}${f}=<missing> "
            continue
        fi
        read -r owner group mode <<EOF
$(timeout 10 stat -c '%U %G %a' "${f}" 2>/dev/null)
EOF
        detail="${detail}${f}=${owner:-?}:${group:-?}:${mode:-?} "
        if [ "${owner}" != "root" ] || [ "${group}" != "root" ] || [ $((0${mode} & 022)) -ne 0 ]; then
            bad="${bad}${f}=${owner:-?}:${group:-?}:${mode:-?} "
        fi
    done <"${KEYS}"

    LOG_INFO "key 文件属主/权限明细: ${detail:-<none>}; 不合规: ${bad:-<none>}"

    result=1
    if [ "${total}" -ge 1 ] && [ -z "${bad}" ]; then
        result=0
    fi
    printf 'object=repo-key-files expected=root:root,no-gw-ow actual_total=%s bad=%s\n' \
        "${total}" "${bad:-none}" >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "期望 repo gpgkey 与 /etc/pki/rpm-gpg 下每个 key 文件属主 root:root 且组/其他不可写, 实测 ${total} 个文件中不合规: '${bad:-<none>}', 全量明细 '${detail:-<none>}'" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
