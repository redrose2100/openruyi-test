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
# @Desc      :   Security test: oscap evaluates the distribution's own profile to completion and writes results XML
# @TC        :   TC-SEC-BAS-01
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/hardening/baseline-compliance/baseline_compliance_lib.sh"

# 实测：256 条规则单次 xccdf eval 约 1–3 分钟；给 10 分钟上界（含装包时间余量）。
EXECUTE_T=600
TEST_DIR="/tmp/security_baseline_compliance_01_eval"
RESULTS="${TEST_DIR}/results.xml"

# 边界：只对本发行版自带 profile 下结论；oscap 通过 ≠ CIS 达标（设计文档 §1.1）。
function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 30 rm -rf "${TEST_DIR}"
    timeout 30 mkdir -p "${TEST_DIR}"
    bc_require_tools
    DS=$(bc_resolve_ds "${TEST_DIR}")
    PROFILE=$(bc_resolve_profile "${DS}" "${TEST_DIR}")
    LOG_INFO "datastream=${DS} profile='${PROFILE}'"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    eval_rc=0
    bc_run_eval "${DS}" "${PROFILE}" "${RESULTS}" "${TEST_DIR}/oscap.out" || eval_rc=$?
    # oscap 退出码语义：0=全部规则通过；2=评估完成但有规则不通过/有 error；其它=工具自身失败。
    case "${eval_rc}" in
        0 | 2) eval_ok=0 ;;
        *) eval_ok=1 ;;
    esac
    LOG_INFO "oscap xccdf eval rc=${eval_rc} (0=全部通过, 2=有规则不通过), results=$(test -s "${RESULTS}" && echo 非空 || echo 缺失)"

    # 一条判定两步取值：先判 oscap 真的跑完（rc ∈ {0,2}），再判它写出了非空的 results XML。
    # 只判 rc 会把"评估成功但没落盘"放过；只判文件会把"工具崩了留下半个文件"放过。
    result=1
    detail="结论不成立"
    if [ "${eval_ok}" -ne 0 ]; then
        detail="oscap 未正常完成 (rc=${eval_rc}, 期望 0 或 2)"
    elif [ ! -s "${RESULTS}" ]; then
        detail="results XML 缺失或为空"
    else
        result=0
        detail="oscap 评估完成并产出 results XML"
    fi

    echo "object=oscap-eval expected=rc-in-0-2-and-results-xml actual-rc=${eval_rc} actual-results=$(test -s "${RESULTS}" && wc -c <"${RESULTS}" || echo 0)-bytes detail=${detail}" \
        >"${TEST_DIR}/evidence.log"
    CHECK_RESULT "${result}" 0 0 "期望 oscap xccdf eval 在自带 profile '${PROFILE}' 上跑完 (rc ∈ {0,2}) 并产出非空 results XML, 实测 rc=${eval_rc}, 判定='${detail}'; oscap 输出尾部: $(tail -n 5 "${TEST_DIR}/oscap.out" | tr '\n' ' ' | head -c 500)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 30 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
