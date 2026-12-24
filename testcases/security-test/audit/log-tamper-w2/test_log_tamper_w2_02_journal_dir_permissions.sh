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
# @Desc      :   Security test: journal directories are not writable by unprivileged users (root-owned, no world write)
# @TC        :   TC-SEC-LTW2-02
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/audit/log-tamper-w2/log_tamper_w2_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/sec_log_tamper_w2_02_dir_perm"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    seen=0
    bad=""
    detail=""
    for dir in /var/log/journal /run/log/journal; do
        [ -d "${dir}" ] || continue
        seen=$((seen + 1))
        verdict=$(ltw2_perm_verdict "${dir}" root "" 002)
        detail="${detail}${dir}=${verdict} "
        [ "${verdict}" = "ok" ] || bad="${bad}${dir}=${verdict} "
    done
    LOG_INFO "journal 目录明细: ${detail:-<none>}; 不合规: ${bad:-<none>}"

    result=1
    # 正对照：两个目录都不存在说明系统根本没用 journal 落盘，不能算通过。
    if [ "${seen}" -ge 1 ] && [ -z "${bad}" ]; then
        result=0
    fi
    printf 'object=journal-directory-permissions expected=root-owned,no-world-write actual_seen=%s bad=%s\n' \
        "${seen}" "${bad:-none}" >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "期望 /var/log/journal 或 /run/log/journal 存在且属主 root、其他用户不可写, 实测目录 ${seen} 个, 不合规: '${bad:-<none>}', 明细 '${detail:-<none>}'" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
