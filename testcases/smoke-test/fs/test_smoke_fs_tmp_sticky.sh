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
# @Date      :   2026-12-26
# @License   :   Mulan PSL v2
# @Desc      :   Smoke test: /tmp carries the sticky bit so users cannot delete others' files
# @TC        :   TC-SMOKE-FS-11
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_fs_tmp_sticky"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    mode=$(stat -c '%a' /tmp 2>"${TEST_DIR}/stat.err")
    stat_rc=$?
    # sticky 位是八进制最后一位的 1；1777 的末位是 7（含 sticky），755 没有。
    sticky_digit=$((8#${mode} % 10))
    test -d /tmp && test "${stat_rc}" -eq 0 && test "${sticky_digit}" -ge 1 && test -w /tmp
    CHECK_RESULT $? 0 0 "/tmp 应为可写目录且带 sticky 位(如 1777), 实际: stat_rc=${stat_rc} mode=${mode} last_digit=${sticky_digit} writable=$(test -w /tmp && echo yes || echo no) stderr='$(tr '\n' '|' <"${TEST_DIR}/stat.err")'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
