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
# @Desc      :   Security test: auditd's configuration is root-owned and not writable by group/world
# @TC        :   TC-SEC-LTW2-07
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/audit/log-tamper-w2/log_tamper_w2_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/sec_log_tamper_w2_07_auditd_conf"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    ltw2_note_audit_disabled
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    bad=""
    detail=""
    for f in /etc/audit/auditd.conf /etc/audit/audit.rules /etc/audit/rules.d; do
        [ -e "${f}" ] || continue
        verdict=$(ltw2_perm_verdict "${f}" root "" 022)
        detail="${detail}${f}=${verdict} "
        [ "${verdict}" = "ok" ] || bad="${bad}${f}=${verdict} "
    done
    count=$(printf '%s' "${detail}" | grep -c '=' || true)
    LOG_INFO "audit 配置明细: ${detail:-<none>}; 不合规: ${bad:-<none>}"

    result=1
    if [ "${count}" -ge 1 ] && [ -z "${bad}" ]; then
        result=0
    fi
    printf 'object=auditd-config-permissions expected=root-owned,no-gw-ow actual_files=%s bad=%s\n' \
        "${count}" "${bad:-none}" >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "期望 auditd.conf/audit.rules/rules.d 属主 root 且组/其他不可写, 实测 ${count} 项中不合规: '${bad:-<none>}', 明细 '${detail:-<none>}'" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
