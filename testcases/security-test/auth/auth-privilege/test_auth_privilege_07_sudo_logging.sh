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
# @Desc      :   Security test: a real sudo invocation lands in the journal or /var/log/secure
# @TC        :   TC-SEC-APR-07
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=180
TEST_DIR="/tmp/security_auth_privilege_07_sudo_logging"
SECURE_LOG=/var/log/secure

# 判据：执行一次真实的 sudo（root 调用 /usr/bin/true），随后在同一时间窗内必须能
# 在 journalctl -t sudo 或 /var/log/secure 里找到带 COMMAND= 的记录。
# 只看"文件存在/配置里有 log_output"会被"日志目录没写权限/rsyslog 没跑"骗过去，
# 所以这里断言的是本次调用的落盘证据。
function count_evidence() {
    local file=$1
    timeout 20 awk '/COMMAND=(\/usr\/bin\/true|\/bin\/true)/ { n++ } END { print n + 0 }' "${file}"
}

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    if [ "$(timeout 10 id -u)" -ne 0 ]; then
        LOG_ERROR "前置校验失败: 需要 root 执行 sudo 并读日志 (期望 uid=0, 实测 uid=$(timeout 10 id -u))"
        exit 1
    fi
    if ! command -v sudo >/dev/null 2>&1; then
        ( DNF_INSTALL "sudo" )
        install_rc=$?
        if ! command -v sudo >/dev/null 2>&1; then
            LOG_ERROR "前置校验失败: sudo 缺失且安装后仍不可用 (DNF_INSTALL rc=${install_rc}; dnf list --available sudo 原文: $(timeout 90 dnf list --available sudo 2>&1 | timeout 10 head -n 5 | timeout 10 tr '\n' ' '))"
            exit 1
        fi
        touch "${TEST_DIR}/sudo_installed"
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    start_epoch=$(timeout 10 date +%s)
    timeout 40 sudo -n /usr/bin/true >"${TEST_DIR}/sudo.out" 2>&1
    sudo_rc=$?
    LOG_INFO "sudo -n /usr/bin/true rc=${sudo_rc} 输出='$(timeout 10 tr '\n' '|' <"${TEST_DIR}/sudo.out" | timeout 10 head -c 300)'"

    # journal 是第一来源；journald 不可用（或没有 sudo 单元日志）时回落 /var/log/secure。
    journal_count=0
    if command -v journalctl >/dev/null 2>&1; then
        timeout 40 journalctl -t sudo --since "@${start_epoch}" --no-pager >"${TEST_DIR}/journal.out" 2>&1
        journal_count=$(count_evidence "${TEST_DIR}/journal.out")
    fi
    secure_count=0
    if [ -r "${SECURE_LOG}" ]; then
        timeout 20 tail -n 400 "${SECURE_LOG}" >"${TEST_DIR}/secure.tail"
        secure_count=$(count_evidence "${TEST_DIR}/secure.tail")
    fi
    LOG_INFO "本次 sudo 的日志证据: journal=${journal_count} 条, ${SECURE_LOG}(tail 400)=${secure_count} 条"

    verdict=0
    [ "${sudo_rc}" -eq 0 ] || verdict=1
    { [ "${journal_count}" -ge 1 ] || [ "${secure_count}" -ge 1 ]; } || verdict=1

    test "${verdict}" -eq 0
    CHECK_RESULT $? 0 0 "object=sudo 审计落盘 expected 一次 sudo 后有 COMMAND= 记录 actual sudo rc=${sudo_rc} journal 命中=${journal_count} secure 命中=${secure_count}; journal='$(timeout 10 tr '\n' '|' <"${TEST_DIR}/journal.out" 2>/dev/null | timeout 10 head -c 300)'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    if [ -f "${TEST_DIR}/sudo_installed" ]; then
        DNF_REMOVE
    fi
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
