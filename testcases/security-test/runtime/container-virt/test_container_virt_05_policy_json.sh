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
# @Desc      :   Security test: the container signature policy parses as JSON; an accept-all posture is recorded as evidence
# @TC        :   TC-SEC-CV-05
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/runtime/container-virt/container_virt_lib.sh"

EXECUTE_T=300
TEST_DIR="/tmp/sec_container_virt_05_policy_json"

# 判据（路径从 rpm -ql 取，内容按全文匹配）：
#   A containers-common 提供的 policy.json 必须存在且可解析为 JSON（判红）；
#   B 是否出现 `insecureAcceptAnything` 只作证据：上游默认就是 accept-all，
#     这条不判红，日志打 evidence: container-policy=accept-all|restrictive。
# `podman image trust show` 的输出一并打印作旁证。

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    cv_require_podman "${TEST_DIR}/podman_info.txt"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    policy=$(timeout 30 rpm -ql containers-common 2>/dev/null | grep -E '/policy\.json$' | head -n 1)
    if [ -z "${policy}" ]; then
        policy="/etc/containers/policy.json"
    fi

    insecure_hits=""
    parse_ok=0
    if [ -r "${policy}" ]; then
        insecure_hits=$(timeout 10 grep -c 'insecureAcceptAnything' "${policy}" 2>"${TEST_DIR}/grep.err")
        grep_rc=$?
        case "${grep_rc}" in
            0 | 1) ;;
            *)
                LOG_ERROR "取值失败: grep -c insecureAcceptAnything '${policy}' rc=${grep_rc} (期望 0 或 1); stderr: $(tr '\n' '|' <"${TEST_DIR}/grep.err" | head -c 300)"
                insecure_hits=""
                ;;
        esac
        case "${insecure_hits}" in
            '' | *[!0-9]*) insecure_hits="" ;;
        esac
        if command -v python3 >/dev/null 2>&1; then
            timeout 30 python3 -c 'import json,sys; json.load(open(sys.argv[1]))' "${policy}" 2>"${TEST_DIR}/json.err"
            parse_rc=$?
        else
            # 没有 python3 时退回结构特征：必须含 transports 段落。
            timeout 10 grep -q '"transports"' "${policy}"
            parse_rc=$?
        fi
        if [ "${parse_rc}" -eq 0 ]; then
            parse_ok=1
        else
            LOG_ERROR "policy.json 不可解析: ${policy} (期望合法 JSON, 实测 rc=${parse_rc}); 错误: $(tr '\n' '|' <"${TEST_DIR}/json.err" 2>/dev/null | head -c 400); 前 5 行: $(head -n 5 "${policy}" | tr '\n' '|' | head -c 400)"
        fi
        if [ -n "${insecure_hits}" ] && [ "${insecure_hits}" -gt 0 ]; then
            LOG_WARN "policy.json 为 accept-all: ${policy} 含 insecureAcceptAnything ${insecure_hits} 处 (上游默认口径, 仅记录不判红); 命中行: $(timeout 10 grep -n 'insecureAcceptAnything' "${policy}" | head -n 5 | tr '\n' '|' | head -c 400)"
            LOG_INFO "evidence: container-policy=accept-all"
        elif [ -n "${insecure_hits}" ]; then
            LOG_INFO "evidence: container-policy=restrictive"
        fi
    else
        LOG_ERROR "policy.json 不存在: '${policy}' 不可读 (期望 containers-common 提供, 实测 $(timeout 10 ls -l "${policy}" 2>&1 | tr '\n' '|')); rpm -ql containers-common 命中: $(timeout 30 rpm -ql containers-common 2>/dev/null | grep -c 'policy') 条"
    fi

    trust_out=$(cv_podman image trust show 2>&1 | tr '\n' '|' | head -c 500)
    LOG_INFO "policy=${policy} insecureAcceptAnything 命中=${insecure_hits} 解析ok=${parse_ok}; podman image trust show: ${trust_out}"

    [ -r "${policy}" ] && [ "${parse_ok}" -eq 1 ] && [ -n "${insecure_hits}" ]
    result=$?
    CHECK_RESULT "${result}" 0 0 "object=容器镜像签名策略 ${policy} expected 存在且为合法 JSON (accept-all 仅记录证据) actual 命中=${insecure_hits:-<unavailable>} 解析ok=${parse_ok} podman image trust show='${trust_out}'" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
