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
# @Desc      :   Security test: a persistent audit rule set is shipped on disk (at least one *.rules with a real rule)
# @TC        :   TC-SEC-LTW2-10
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/audit/log-tamper-w2/log_tamper_w2_lib.sh"

EXECUTE_T=90
TEST_DIR="/tmp/sec_log_tamper_w2_10_rule_files"
FILES="${TEST_DIR}/rule-files.txt"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    ltw2_note_audit_disabled
    {
        [ -f /etc/audit/audit.rules ] && printf '%s\n' /etc/audit/audit.rules
        find /etc/audit/rules.d -maxdepth 1 -type f -name '*.rules' 2>/dev/null
    } | sort -u >"${FILES}"
    LOG_INFO "审计规则文件 $(grep -c . "${FILES}" 2>/dev/null || true) 个"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    files=$(grep -c . "${FILES}" 2>/dev/null || true)
    rules=0
    detail=""
    while IFS= read -r f; do
        [ -n "${f}" ] || continue
        count=$(grep -cE '^[[:space:]]*-[waAfFb]' "${f}" 2>/dev/null || true)
        detail="${detail}${f}=${count} "
        rules=$((rules + count))
    done <"${FILES}"
    LOG_INFO "规则文件 $(files) 个, 有效规则 ${rules} 条: ${detail:-<none>}"

    result=1
    if [ "${files}" -ge 1 ] && [ "${rules}" -ge 1 ]; then
        result=0
    fi
    printf 'object=persistent-audit-rules expected=files>=1,rules>=1 actual_files=%s actual_rules=%s\n' \
        "${files}" "${rules}" >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "期望落盘至少 1 条审计规则 (/etc/audit/rules.d/*.rules 或 audit.rules), 实测规则文件 ${files} 个、有效规则 ${rules} 条: ${detail:-<none>}; audit 包: $(timeout 60 rpm -q audit 2>&1 | tr '\n' ' ' | head -c 200)" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
