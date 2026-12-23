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
# @Desc      :   Security test: every rule-result in the results XML is machine-parseable into a known state
# @TC        :   TC-SEC-BAS-07
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/hardening/baseline-compliance/baseline_compliance_lib.sh"

EXECUTE_T=600
TEST_DIR="/tmp/security_baseline_compliance_07_xml_parse"
RESULTS="${TEST_DIR}/results.xml"

# 判据：results XML 里的每条 <rule-result> 都必须能被解析成四类状态之一
# （pass / fail / notapplicable / error），且三类主要状态 + error 之和等于 rule-result 总数。
# unknown>0 表示解析器跟不上 XML 结构（例如 oscap 改了元素名），后续所有计数用例
# 都会静默变成 0，所以这条是"解析链路"的守卫。

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 30 rm -rf "${TEST_DIR}"
    timeout 30 mkdir -p "${TEST_DIR}"
    bc_require_tools
    DS=$(bc_resolve_ds "${TEST_DIR}")
    PROFILE=$(bc_resolve_profile "${DS}" "${TEST_DIR}")
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    eval_rc=0
    bc_run_eval "${DS}" "${PROFILE}" "${RESULTS}" "${TEST_DIR}/oscap.out" || eval_rc=$?

    # 独立计数：XML 里 <rule-result 的出现次数（解析器的输入规模），与解析输出比对。
    xml_rule_results=$(grep -c '<rule-result' "${RESULTS}" 2>/dev/null || true)
    extract_rc=0
    bc_extract_rule_results "${RESULTS}" "${TEST_DIR}/rules.txt" || extract_rc=$?
    bc_summarize "${TEST_DIR}/rules.txt" "${TEST_DIR}/summary.txt" || summarize_rc=$?
    total=$(bc_get "${TEST_DIR}/summary.txt" "total")
    pass=$(bc_get "${TEST_DIR}/summary.txt" "pass")
    fail=$(bc_get "${TEST_DIR}/summary.txt" "fail")
    na=$(bc_get "${TEST_DIR}/summary.txt" "notapplicable")
    err=$(bc_get "${TEST_DIR}/summary.txt" "error")
    unk=$(bc_get "${TEST_DIR}/summary.txt" "unknown")
    sum=$((pass + fail + na + err))
    LOG_INFO "XML 中 <rule-result> 出现 ${xml_rule_results} 次, 解析出 total=${total}, pass=${pass} fail=${fail} notapplicable=${na} error=${err} unknown=${unk}, 四类之和=${sum}"

    result=1
    detail="结论不成立"
    if [ ! -s "${RESULTS}" ] || [ "${extract_rc}" -ne 0 ]; then
        detail="results XML 缺失或抽不出规则级结果 (oscap rc=${eval_rc}, 抽出 rc=${extract_rc})"
    elif [ "${summarize_rc}" -ne 0 ] || [ -z "${total}" ]; then
        detail="汇总失败 (total='${total}')"
    elif [ "${total}" -lt "${xml_rule_results}" ]; then
        detail="解析出的规则结果 ${total} 条少于 XML 里 <rule-result> 的出现次数 ${xml_rule_results}, 有规则未被解析"
    elif [ "${unk}" -ne 0 ]; then
        detail="有 ${unk} 条规则结果无法归类（state 不在四类之内，或抽不到 rule id）"
    elif [ "${sum}" -ne "${total}" ]; then
        detail="四类之和 ${sum} 不等于解析总数 ${total}"
    elif [ "$((pass + fail))" -eq 0 ]; then
        detail="pass 与 fail 都为 0，无法证明解析能区分通过与不通过"
    else
        result=0
        detail="rule-result 全部可解析: total=${total} (pass=${pass} fail=${fail} notapplicable=${na} error=${err}), 三类主要状态与 error 之和 = 规则数"
    fi

    echo "object=results-xml-parse expected=all-rule-results-classified actual-total=${total:-none} actual-xml-count=${xml_rule_results} actual-sum=${sum:-none} detail=${detail}" \
        >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "期望 results XML 可机器解析且计数自洽 (每条 <rule-result> 归入 pass/fail/notapplicable/error, 四类之和 = 规则数, unknown=0), 实测 XML 中 rule-result=${xml_rule_results} 解析 total=${total:-<无>} pass=${pass:-<无>} fail=${fail:-<无>} notapplicable=${na:-<无>} error=${err:-<无>} unknown=${unk:-<无>} 四类之和=${sum:-<无>}, 判定='${detail}'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 30 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
