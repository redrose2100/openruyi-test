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
# @Desc      :   Security test: podman has a default seccomp profile with a deny default action (path from rpm -ql)
# @TC        :   TC-SEC-CV-02
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/security-test/runtime/container-virt/container_virt_lib.sh"

EXECUTE_T=300
TEST_DIR="/tmp/sec_container_virt_02_seccomp_profile"

# 判据（生效值 + 内容语义，路径从 rpm -ql 取）：
#   A `podman info --format '{{.Host.Security.SECCOMPEnabled}}'` 必须是 true；
#   B containers-common 提供的 seccomp profile 必须存在、可解析为 JSON，
#     且 defaultAction 不是 SCMP_ACT_ALLOW / SCMP_ACT_NOTIFY 之外的放行口径
#     （podman 默认 profile 是 SCMP_ACT_ERRNO = 默认拒绝）。
# 只断言"文件在"不够：profile 写成全放行同样等于没开 seccomp。

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    cv_require_podman "${TEST_DIR}/podman_info.txt"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    seccomp_enabled=$(cv_podman info --format '{{.Host.Security.SECCOMPEnabled}}' 2>"${TEST_DIR}/seccomp.err" | tr -d '[:space:]')
    LOG_INFO "podman info SECCOMPEnabled='${seccomp_enabled}'"

    profile=$(timeout 30 rpm -ql containers-common 2>/dev/null | grep -E '/seccomp\.json$' | head -n 1)
    if [ -z "${profile}" ]; then
        profile="/usr/share/containers/seccomp.json"
    fi
    default_action=""
    profile_ok=0
    if [ -r "${profile}" ]; then
        if command -v python3 >/dev/null 2>&1; then
            default_action=$(timeout 30 python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); print(d.get("defaultAction",""))' "${profile}" 2>"${TEST_DIR}/json.err")
            py_rc=$?
        else
            py_rc=1
            LOG_WARN "python3 不可用, 退回文本解析 seccomp profile"
        fi
        if [ "${py_rc:-1}" -ne 0 ]; then
            default_action=$(timeout 10 sed -n 's/.*"defaultAction"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' "${profile}" | head -n 1)
        fi
        case "${default_action}" in
            SCMP_ACT_ERRNO | SCMP_ACT_KILL | SCMP_ACT_KILL_PROCESS | SCMP_ACT_KILL_THREAD | SCMP_ACT_TRAP | SCMP_ACT_LOG)
                profile_ok=1
                ;;
            *)
                LOG_ERROR "seccomp profile 默认动作不收敛: ${profile} defaultAction='${default_action}' (期望 SCMP_ACT_ERRNO/KILL/TRAP/LOG 之一, 实测 '${default_action}'); 解析错误: $(tr '\n' '|' <"${TEST_DIR}/json.err" 2>/dev/null | head -c 300)"
                ;;
        esac
    else
        LOG_ERROR "默认 seccomp profile 不存在: '${profile}' 不可读 (期望 containers-common 提供, 实测 $(timeout 10 ls -l "${profile}" 2>&1 | tr '\n' '|')); rpm -ql containers-common 命中: $(timeout 30 rpm -ql containers-common 2>/dev/null | grep -c 'seccomp') 条"
    fi
    LOG_INFO "seccomp profile=${profile} defaultAction='${default_action}'"

    [ "${seccomp_enabled}" = "true" ] && [ "${profile_ok}" -eq 1 ]
    result=$?
    CHECK_RESULT "${result}" 0 0 "object=podman 默认 seccomp expected SECCOMPEnabled=true 且 profile defaultAction 收敛 actual enabled='${seccomp_enabled}' profile='${profile}' defaultAction='${default_action}'" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
