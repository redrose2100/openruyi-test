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
# @Desc      :   Security test: no journal file is readable or writable by other users (no o+r/o+w/o+x)
# @TC        :   TC-SEC-LTW2-03
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/audit/log-tamper-w2/log_tamper_w2_lib.sh"

EXECUTE_T=120
TEST_DIR="/tmp/sec_log_tamper_w2_03_file_perm"
FILES="${TEST_DIR}/journals.txt"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    find /var/log/journal /run/log/journal -type f -name '*.journal' 2>/dev/null | sort | head -n 200 >"${FILES}"
    LOG_INFO "journal 文件 $(grep -c . "${FILES}" 2>/dev/null || true) 个"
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
        mode=$(printf '%s' "${meta}" | awk '{print $3}')
        detail="${detail}${f##*/}=${owner:-?}:${mode:-?} "
        if [ "${owner}" != "root" ] || [ $((0${mode} & 007)) -ne 0 ]; then
            bad="${bad}${f##*/}=${owner:-?}:${mode:-?} "
        fi
    done <"${FILES}"
    LOG_INFO "文件权限明细(前 15): $(printf '%s' "${detail}" | cut -c1-500); 不合规: ${bad:-<none>}"

    result=1
    if [ "${total}" -ge 1 ] && [ -z "${bad}" ]; then
        result=0
    fi
    printf 'object=journal-file-permissions expected=root-owned,mode-no-o-bits actual_total=%s bad=%s\n' \
        "${total}" "${bad:-none}" >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "期望每个 journal 文件属主 root 且其他用户无任何权限, 实测 ${total} 个文件中不合规: '${bad:-<none>}'" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
