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
# @Desc      :   Security test: fstrim is available and the distro ships the fstrim.timer unit (enabled state recorded)
# @TC        :   TC-SEC-DP-08
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=180
TEST_DIR="/tmp/sec_dataprotect_08_fstrim_status"

# 判据（可判定的部分才断言，口径见设计文档 §8 data-protection +5）：
#   A `fstrim` 必须可用且能执行（`--version` rc=0）——缺失先 DNF_INSTALL util-linux；
#   B 发行版必须随包提供 `fstrim.timer` 这个 unit（systemctl cat 成功）。
# `systemctl is-enabled fstrim.timer` 只记录不判定：是否启用属运维策略，
#   设计文档明确"未启用仅记录"。
# 断言 B 的意义：unit 不存在时用户想启用也启不了，属打包缺口，必须红。

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    timeout 10 mkdir -p "${TEST_DIR}"
    if ! command -v fstrim >/dev/null 2>&1; then
        install_rc=0
        (DNF_INSTALL "util-linux") || install_rc=$?
        LOG_WARN "fstrim 缺失, DNF_INSTALL \"util-linux\" rc=${install_rc}"
    fi
    if ! command -v fstrim >/dev/null 2>&1; then
        LOG_ERROR "前置缺失: fstrim 不可用 (期望 util-linux 提供, 实测 command -v fstrim 为空); rpm -q --whatprovides fstrim: $(timeout 30 rpm -q --whatprovides fstrim 2>&1 | tr '\n' '|'); dnf list --available util-linux: $(timeout 60 dnf list --available util-linux 2>&1 | tail -n 5 | tr '\n' '|')"
        exit 1
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    fstrim_path=$(command -v fstrim 2>/dev/null)
    timeout 30 fstrim --version >"${TEST_DIR}/version.out" 2>&1
    version_rc=$?
    version_line=$(head -n 1 "${TEST_DIR}/version.out")
    LOG_INFO "fstrim=${fstrim_path} --version rc=${version_rc}: '${version_line}'"

    timeout 30 systemctl cat fstrim.timer >"${TEST_DIR}/timer.out" 2>"${TEST_DIR}/timer.err"
    timer_rc=$?
    timer_enabled=$(timeout 30 systemctl is-enabled fstrim.timer 2>&1 | head -n 1)
    timer_active=$(timeout 30 systemctl is-active fstrim.timer 2>&1 | head -n 1)
    unit_files=$(timeout 30 systemctl list-unit-files --no-legend fstrim.timer 2>/dev/null | head -n 2 | tr '\n' '|')
    LOG_INFO "fstrim.timer: cat rc=${timer_rc}; is-enabled='${timer_enabled}'; is-active='${timer_active}'; unit-files='${unit_files}'"

    if [ "${version_rc}" -ne 0 ]; then
        LOG_ERROR "fstrim 不可执行: --version rc=${version_rc} (期望 0); 输出: $(tr '\n' '|' <"${TEST_DIR}/version.out" | head -c 400); 文件属性: $(timeout 10 ls -l "${fstrim_path}" 2>&1 | tr '\n' '|')"
    fi
    if [ "${timer_rc}" -ne 0 ]; then
        LOG_ERROR "fstrim.timer 不存在: systemctl cat fstrim.timer rc=${timer_rc} (期望 0, 发行版应随 util-linux 提供该 unit); stderr: $(tr '\n' '|' <"${TEST_DIR}/timer.err" | head -c 300); unit-files: '${unit_files}'; rpm -ql util-linux 中 fstrim 相关: $(timeout 30 rpm -ql util-linux 2>/dev/null | grep -i fstrim | tr '\n' '|' | head -c 400)"
    fi

    [ "${version_rc}" -eq 0 ] && [ "${timer_rc}" -eq 0 ]
    result=$?
    CHECK_RESULT "${result}" 0 0 "object=fstrim 可用性与 fstrim.timer unit expected fstrim --version rc=0 且 unit 存在 actual fstrim='${fstrim_path}' version_rc=${version_rc} timer_cat_rc=${timer_rc} is-enabled='${timer_enabled}' is-active='${timer_active}'" 1

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    timeout 10 rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
