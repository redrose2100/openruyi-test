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
# @Date      :   2026-12-18
# @License   :   Mulan PSL v2
# @Desc      :   Smoke test: auditctl reports the audit subsystem status when packaged
# @TC        :   TC-SMOKE-LOG-10
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_log_audit_status_optional"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    if ! command -v auditctl >/dev/null 2>&1; then
        LOG_INFO "[skip-optional] auditctl not packaged"
        exit 0
    fi
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    auditctl -s >"${TEST_DIR}/audit.log" 2>"${TEST_DIR}/audit.err"
    audit_rc=$?
    # 环境不具备（内核未启用 audit，auditctl 打不开 netlink socket）→ 留痕跳过，
    # 不是把红改成绿：只在这个确切错误上跳过，其余非零 rc 仍按下面三条断言判红。
    if [ "${audit_rc}" -ne 0 ] && grep -qi 'Cannot open netlink audit socket' "${TEST_DIR}/audit.err"; then
        LOG_WARN "skip: kernel audit is disabled, auditctl cannot open the netlink socket (rc=${audit_rc}, stderr=$(tr '\n' '|' <"${TEST_DIR}/audit.err"))"
        return
    fi
    enabled=$(grep -cE '^enabled[[:space:]]+[0-9]+' "${TEST_DIR}/audit.log")
    pid_field=$(awk '/^pid[[:space:]]+/ {print $2}' "${TEST_DIR}/audit.log")

    test "${audit_rc}" -eq 0 && test "${enabled}" -eq 1 && test -n "${pid_field}"
    CHECK_RESULT $? 0 0 "auditctl -s 应输出 enabled 与 pid 字段, 实际: rc=${audit_rc} enabled_fields=${enabled} pid='${pid_field}' output='$(tr '\n' '|' <"${TEST_DIR}/audit.log")' stderr='$(cat "${TEST_DIR}/audit.err")'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
