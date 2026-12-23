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
# @Desc      :   Security test: evaluated rule count and family count stay within the committed baseline
# @TC        :   TC-SEC-BAS-03
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/hardening/baseline-compliance/baseline_compliance_lib.sh"

EXECUTE_T=600
TEST_DIR="/tmp/security_baseline_compliance_03_rules_families"
RESULTS="${TEST_DIR}/results.xml"
BASELINE_FILE="${OET_PATH}/testcases/security-test/hardening/baseline-compliance/baseline/score.txt"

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

    rules_min=$(bc_baseline_get "${BASELINE_FILE}" "rules_min")
    families_min=$(bc_baseline_get "${BASELINE_FILE}" "families_min")
    if ! printf '%s' "${rules_min}" | grep -qE '^[0-9]+$' ||
        ! printf '%s' "${families_min}" | grep -qE '^[0-9]+$'; then
        LOG_ERROR "前置校验失败: 基线文件里取不到数字 rules_min/families_min (实测 rules_min='${rules_min}' families_min='${families_min}')"
        exit 1
    fi

    eval_rc=0
    bc_run_eval "${DS}" "${PROFILE}" "${RESULTS}" "${TEST_DIR}/oscap.out" || eval_rc=$?
    extract_rc=0
    bc_extract_rule_results "${RESULTS}" "${TEST_DIR}/rules.txt" || extract_rc=$?
    summarize_rc=0
    bc_summarize "${TEST_DIR}/rules.txt" "${TEST_DIR}/summary.txt" || summarize_rc=$?
    total=$(bc_get "${TEST_DIR}/summary.txt" "total")
    families=$(bc_get "${TEST_DIR}/summary.txt" "families")
    LOG_INFO "评估规则数 total=${total}, family 数 families=${families}; 基线 rules_min=${rules_min} families_min=${families_min}; 抽取 rc=${extract_rc} 汇总 rc=${summarize_rc}"
    LOG_INFO "family 明细: $(sed -n 's/^family=//p' "${TEST_DIR}/summary.txt" | tr '\n' '|' | head -c 800)"

    result=1
    detail="结论不成立"
    if [ ! -s "${RESULTS}" ] || [ "${extract_rc}" -ne 0 ]; then
        detail="results XML 缺失或抽不出规则级结果 (rc=${eval_rc})"
    elif [ "${summarize_rc}" -ne 0 ] || [ -z "${total}" ] || [ -z "${families}" ]; then
        detail="汇总失败 (total='${total}' families='${families}')"
    elif [ "${total}" -lt "${rules_min}" ]; then
        detail="评估规则数 ${total} 低于基线下限 ${rules_min}（profile 被替换或规则被砍）"
    elif [ "${families}" -lt "${families_min}" ]; then
        detail="family 数 ${families} 低于基线下限 ${families_min}"
    else
        result=0
        detail="规则数 ${total} >= ${rules_min} 且 family 数 ${families} >= ${families_min}"
    fi

    echo "object=oscap-rule-coverage expected=rules>=${rules_min}-and-families>=${families_min} actual-rules=${total:-none} actual-families=${families:-none} detail=${detail}" \
        >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "期望自带 profile '${PROFILE}' 的规则数与 family 数不低于基线 (rules>=${rules_min} families>=${families_min}), 实测 rules=${total:-<无>} families=${families:-<无>}, 判定='${detail}'; family 分布: $(sed -n 's/^family=//p' "${TEST_DIR}/summary.txt" | tr '\n' '|' | head -c 600)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 30 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
