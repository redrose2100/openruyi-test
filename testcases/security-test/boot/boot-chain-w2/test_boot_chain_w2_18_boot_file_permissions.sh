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
# @Desc      :   Security test: every regular file under /boot is root-owned and not writable by group/world
# @TC        :   TC-SEC-BCW2-18
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/boot/boot-chain-w2/boot_chain_w2_lib.sh"

EXECUTE_T=120
TEST_DIR="/tmp/sec_boot_chain_w2_18_boot_perm"
FILES="${TEST_DIR}/boot-files.txt"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    find /boot -maxdepth 2 -type f 2>/dev/null | sort >"${FILES}"
    LOG_INFO "/boot 普通文件 $(grep -c . "${FILES}" 2>/dev/null || true) 个"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    total=$(grep -c . "${FILES}" 2>/dev/null || true)
    bad=""
    detail=""
    while IFS= read -r f; do
        [ -n "${f}" ] || continue
        meta=$(timeout 10 stat -c '%U %G %a' "${f}" 2>/dev/null)
        owner=$(printf '%s' "${meta}" | awk '{print $1}')
        group=$(printf '%s' "${meta}" | awk '{print $2}')
        mode=$(printf '%s' "${meta}" | awk '{print $3}')
        detail="${detail}${f}=${owner:-?}:${group:-?}:${mode:-?} "
        if [ "${owner}" != "root" ] || [ "${group}" != "root" ] || [ $((0${mode} & 022)) -ne 0 ]; then
            bad="${bad}${f}=${owner:-?}:${group:-?}:${mode:-?} "
        fi
    done <"${FILES}"

    LOG_INFO "/boot 权限明细(前 12): $(printf '%s' "${detail}" | cut -c1-700); 不合规: ${bad:-<none>}"

    result=1
    if [ "${total}" -ge 1 ] && [ -z "${bad}" ]; then
        result=0
    fi
    printf 'object=boot-file-permissions expected=root:root,no-gw-ow actual_total=%s bad=%s\n' \
        "${total}" "${bad:-none}" >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "期望 /boot 下每个普通文件属主 root:root 且组/其他不可写, 实测 ${total} 个文件中不合规: '${bad:-<none>}'" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
