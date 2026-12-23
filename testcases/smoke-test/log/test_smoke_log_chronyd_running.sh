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
# @Desc      :   Smoke test: install chrony, start chronyd, then assert it is active and running as a process
# @TC        :   TC-SMOKE-LOG-08
# #############################################

# 按用户手册路径复现 issue #5（chrony 安装后 chronyd.service 无法启动：
# /var/lib/chrony 不存在，status=226/NAMESPACE）。镜像默认不装 chrony，旧写法
# （LoadState=not-found 就判红）只测出“没装”，测不出这个真实缺陷。这里统一走
# “装→起→验”：先装包再启动，断言 is-active=active 且 pids>0；失败消息带
# start_rc / is_active / ls_rc / ls_err / journal / rpm_q 原文，红的时候就是 #5 的原文症状。

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=300
TEST_DIR="/tmp/smoke_log_chronyd_running"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    if ! rpm -q chrony >/dev/null 2>&1; then
        DNF_INSTALL "chrony"
    fi
    if ! rpm -q chrony >/dev/null 2>&1; then
        LOG_ERROR "chrony 安装失败: $(rpm -q chrony 2>&1 || true)"
        exit 1
    fi
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    # 只停“本用例启动、且启动前不是 active”的实例，post_test 据此恢复。
    was_active=$(systemctl is-active chronyd 2>/dev/null || true)
    chronyd_started=0
    if [ "${was_active}" != "active" ]; then
        chronyd_started=1
    fi

    systemctl start chronyd >"${TEST_DIR}/start.out" 2>"${TEST_DIR}/start.err"
    start_rc=$?
    is_active=$(systemctl is-active chronyd 2>&1)
    journalctl -u chronyd -n 20 --no-pager >"${TEST_DIR}/journal.log" 2>&1
    journal=$(tail -n 20 "${TEST_DIR}/journal.log" | tr '\n' '|')
    ls -ld /var/lib/chrony >"${TEST_DIR}/ls.out" 2>"${TEST_DIR}/ls.err"
    ls_rc=$?
    ls_out=$(cat "${TEST_DIR}/ls.out")
    ls_err=$(tr '\n' '|' <"${TEST_DIR}/ls.err")
    rpm_q=$(rpm -q chrony 2>&1)
    start_err=$(tr '\n' '|' <"${TEST_DIR}/start.err")
    pids=$(proc_pids_by_name chronyd | wc -l)

    LOG_INFO "diag: start_rc=${start_rc} is_active='${is_active}' pids=${pids}"
    LOG_INFO "diag: ls_rc=${ls_rc} ls_out='${ls_out}' ls_err='${ls_err}'"
    LOG_INFO "diag: rpm -q chrony: ${rpm_q}"
    LOG_INFO "diag: chronyd journal (tail 20): ${journal}"

    test "${is_active}" = "active" && test "${pids}" -ge 1
    CHECK_RESULT $? 0 0 "chronyd 应 active 且有守护进程(issue #5 复现: 装 chrony 后启动), 实际: start_rc=${start_rc} is_active='${is_active}' pids=${pids} ls_rc=${ls_rc} ls_out='${ls_out}' ls_err='${ls_err}' journal='${journal}' rpm_q='${rpm_q}' start_err='${start_err}'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    # 不卸载包（DNF_INSTALL 已登记，由框架统一处理）；只停本用例启动的实例。
    if [ "${chronyd_started:-0}" -eq 1 ]; then
        systemctl stop chronyd >/dev/null 2>&1 || true
    fi
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
