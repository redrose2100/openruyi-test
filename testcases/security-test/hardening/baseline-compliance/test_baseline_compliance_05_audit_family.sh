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
# @Desc      :   Security test: the audit family pass rate does not fall below the committed baseline
# @TC        :   TC-SEC-BAS-05
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/hardening/baseline-compliance/baseline_compliance_lib.sh"

EXECUTE_T=600
TEST_DIR="/tmp/security_baseline_compliance_05_audit_family"
RESULTS="${TEST_DIR}/results.xml"
BASELINE_FILE="${OET_PATH}/testcases/security-test/hardening/baseline-compliance/baseline/score.txt"
# audit 口径：规则 id 前缀 audit_* 与 auditd_* 在 bc_summarize 里已合并成 audit。
FAMILY="audit"
BASELINE_KEY="family_audit_pass_pct_min"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 30 rm -rf "${TEST_DIR}"
    timeout 30 mkdir -p "${TEST_DIR}"
    bc_require_tools
    if [ ! -s "${BASELINE_FILE}" ]; then
        LOG_ERROR "前置校验失败: 评分基线缺失 (期望 ${BASELINE_FILE} 存在且非空); 基线必须随用例入库"
        exit 1
    fi
    DS=$(bc_resolve_ds "${TEST_DIR}")
    PROFILE=$(bc_resolve_profile "${DS}" "${TEST_DIR}")
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    floor=$(bc_baseline_get "${BASELINE_FILE}" "${BASELINE_KEY}")
    if ! printf '%s' "${floor}" | grep -qE '^[0-9]+$'; then
        LOG_ERROR "前置校验失败: 基线里取不到数字 ${BASELINE_KEY} (实测 '${floor}')"
        exit 1
    fi

    eval_rc=0
    bc_run_eval "${DS}" "${PROFILE}" "${RESULTS}" "${TEST_DIR}/oscap.out" || eval_rc=$?
    extract_rc=0
    bc_extract_rule_results "${RESULTS}" "${TEST_DIR}/rules.txt" || extract_rc=$?
    bc_summarize "${TEST_DIR}/rules.txt" "${TEST_DIR}/summary.txt" || summarize_rc=$?
    counts=$(bc_family_counts "${TEST_DIR}/summary.txt" "${FAMILY}")
    pass=${counts%% *}
    rest=${counts#* }
    fail=${rest%% *}
    rest=${rest#* }
    na=${rest%% *}
    err=${rest#* }
    pct=$(bc_pass_pct "${pass}" "${fail}")
    LOG_INFO "family ${FAMILY}: pass=${pass} fail=${fail} notapplicable=${na} error=${err} 通过率=${pct:-<无适用规则>}%; 基线下限=${floor}%"

    result=1
    detail="结论不成立"
    if [ -z "${pct}" ]; then
        detail="family ${FAMILY} 在本次评估里没有任何适用规则 (pass+fail=0, notapplicable=${na} error=${err})，该 family 的覆盖率不成立"
    elif [ "${pct}" -lt "${floor}" ]; then
        detail="family ${FAMILY} 通过率 ${pct}% 低于基线下限 ${floor}% (只许不下降)"
    else
        result=0
        detail="family ${FAMILY} 通过率 ${pct}% >= ${floor}%"
    fi

    echo "object=oscap-family-${FAMILY} expected=pass_pct>=${floor} actual-pass=${pass} actual-fail=${fail} actual-pct=${pct:-none} detail=${detail}" \
        >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "期望自带 profile '${PROFILE}' 里 family ${FAMILY} 的通过率不低于基线 ${floor}% (只许不下降), 实测 pass=${pass} fail=${fail} notapplicable=${na} error=${err} 通过率=${pct:-<无适用规则>}%, 判定='${detail}'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 30 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
