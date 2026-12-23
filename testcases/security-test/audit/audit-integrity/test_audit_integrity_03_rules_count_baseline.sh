#!/usr/bin/bash

# Copyright (c) 2026. openRuyi contributors. ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY, OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.

# #############################################
# @Author    :   openruyi-autotest
# @Contact   :   openruyi@osssc.ac.cn
# @Date      :   2026-12-23
# @License   :   Mulan PSL v2
# @Desc      :   Security test: the number of kernel-loaded audit rules (auditctl -l) never drops below the recorded baseline
# @TC        :   TC-SEC-AI-03
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=180

TEST_DIR="/tmp/sec_audit_integrity_03_rules_count_baseline"
SCRIPT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
BASELINE_FILE="${SCRIPT_DIR}/baseline/rules_count.txt"

# 基线随用例入库，禁止现场生成后再比较。基线格式：非注释行里的 `rules_min=<整数>`。
# 基线取 1 的理由写在 baseline/rules_count.txt 里（参考镜像没有 audit-rules 规则集）。
# 断言对象是"内核已加载规则条数"，不是 rules.d 里的文本行数：文本存在但没加载
# 等于审计不生效。

function load_baseline() {
    if [ ! -f "${BASELINE_FILE}" ]; then
        LOG_ERROR "缺少基线文件 ${BASELINE_FILE} (期望随用例入库, 实测不存在)"
        exit 1
    fi
    rules_min=$(grep -v '^[[:space:]]*#' "${BASELINE_FILE}" | grep -oE '(^|[[:space:]])rules_min=[0-9]+' | tail -n 1 | cut -d= -f2)
    case "${rules_min}" in
        '' | *[!0-9]*)
            LOG_ERROR "基线文件 ${BASELINE_FILE} 缺少合法的 rules_min= 整数 (实测 '${rules_min}'); 内容: $(tr '\n' ' ' <"${BASELINE_FILE}" | head -c 400)"
            exit 1
            ;;
    esac
}

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    load_baseline
    cmdline=$(timeout 10 tr -d '\000' < /proc/cmdline 2>/dev/null)
    LOG_INFO "基线 rules_min=${rules_min}; cmdline: ${cmdline}"

    if ! command -v auditctl >/dev/null 2>&1; then
        install_rc=0
        (DNF_INSTALL "audit") || install_rc=$?
        LOG_INFO "DNF_INSTALL audit rc=${install_rc}"
    fi
    if ! command -v auditctl >/dev/null 2>&1; then
        available=$(timeout 60 dnf list --available audit 2>&1 | tr '\n' ' ' | head -c 600)
        LOG_ERROR "前置缺失: auditctl 不可用 (期望 DNF_INSTALL audit 后 command -v auditctl 有输出, 实测为空); dnf list --available audit 原文: ${available}; cmdline: ${cmdline}"
        exit 1
    fi

    timeout 30 auditctl -l >"${TEST_DIR}/rules.loaded" 2>"${TEST_DIR}/rules.err"
    list_rc=$?
    loaded=$(grep -c . "${TEST_DIR}/rules.loaded")
    LOG_INFO "auditctl -l rc=${list_rc}, 已加载规则 ${loaded} 条 (基线 ${rules_min})"$'\n'"$(head -n 25 "${TEST_DIR}/rules.loaded")"
    if [ "${list_rc}" -ne 0 ]; then
        LOG_ERROR "取不到已加载规则: auditctl -l rc=${list_rc} (期望 rc=0); stderr: $(tr '\n' ' ' <"${TEST_DIR}/rules.err" | head -c 300); cmdline: ${cmdline}"
    fi

    [ "${list_rc}" -eq 0 ] && [ "${loaded}" -ge "${rules_min}" ]
    result=$?
    CHECK_RESULT "${result}" 0 0 "object=内核已加载审计规则条数 expected >= 基线 ${rules_min} actual ${loaded} 条 (auditctl -l rc=${list_rc}); 基线文件: ${BASELINE_FILE}; cmdline: ${cmdline}; stderr: $(tr '\n' ' ' <"${TEST_DIR}/rules.err" | head -c 200)" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
