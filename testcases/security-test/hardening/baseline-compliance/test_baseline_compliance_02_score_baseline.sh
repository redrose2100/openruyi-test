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
# @Desc      :   Security test: the profile score does not fall below the committed baseline
# @TC        :   TC-SEC-BAS-02
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/hardening/baseline-compliance/baseline_compliance_lib.sh"

EXECUTE_T=600
TEST_DIR="/tmp/security_baseline_compliance_02_score"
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

    score_min=$(bc_baseline_get "${BASELINE_FILE}" "score_min")
    if ! printf '%s' "${score_min}" | grep -qE '^[0-9]+(\.[0-9]+)?$'; then
        LOG_ERROR "前置校验失败: 基线文件里取不到数字 score_min (实测 score_min='${score_min}')"
        exit 1
    fi

    eval_rc=0
    bc_run_eval "${DS}" "${PROFILE}" "${RESULTS}" "${TEST_DIR}/oscap.out" || eval_rc=$?
    score=$(bc_score "${RESULTS}" 2>/dev/null)
    LOG_INFO "oscap rc=${eval_rc}, results 里的默认打分=${score:-<无>}, 基线下限 score_min=${score_min}"

    # 分数只对发行版自带 profile 成立，不代表任何外部合规体系（设计文档 §1.1）。
    result=1
    detail="结论不成立"
    if [ ! -s "${RESULTS}" ]; then
        detail="results XML 缺失或为空 (rc=${eval_rc})"
    elif [ -z "${score}" ]; then
        detail="results XML 里没有 <score> 元素，无法比对"
    elif ! printf '%s' "${score}" | grep -qE '^[0-9]+(\.[0-9]+)?$'; then
        detail="<score> 取值不是数字: '${score}'"
    elif awk -v s="${score}" -v m="${score_min}" 'BEGIN { exit !(s + 0 >= m + 0) }' ; then
        result=0
        detail="分数 ${score} 不低于基线下限 ${score_min}"
    else
        detail="分数 ${score} 低于基线下限 ${score_min}（只许不下降）"
    fi

    echo "object=oscap-profile-score expected=>=baseline actual-score=${score:-none} baseline=${score_min} profile='${PROFILE}' detail=${detail}" \
        >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "期望自带 profile '${PROFILE}' 的默认打分不低于基线 (score>=${score_min}, 只许不下降), 实测 score=${score:-<无>}, 判定='${detail}'; results=${RESULTS}"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 30 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
