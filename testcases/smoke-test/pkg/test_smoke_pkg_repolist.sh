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
# @Desc      :   Smoke test: dnf repolist enumerates the configured repositories
# @TC        :   TC-SMOKE-PKG-02
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=60
TEST_DIR="/tmp/smoke_pkg_repolist"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    dnf repolist --all >"${TEST_DIR}/repolist.log" 2>"${TEST_DIR}/repolist.err"
    repolist_rc=$?
    repos=$(awk '$1 ~ /^[A-Za-z0-9_.-]+$/ && NF >= 2 && $1 != "repo" {count++} END {print count + 0}' "${TEST_DIR}/repolist.log")
    enabled=$(dnf repolist --enabled 2>/dev/null | awk 'NR > 1 && NF >= 2 {count++} END {print count + 0}')

    test "${repolist_rc}" -eq 0 && test "${repos}" -ge 1 && test "${enabled}" -ge 1
    CHECK_RESULT $? 0 0 "dnf repolist 应至少列出一个已配置且已启用的仓库, 实际: rc=${repolist_rc} all=${repos} enabled=${enabled} stderr='$(cat "${TEST_DIR}/repolist.err")'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
