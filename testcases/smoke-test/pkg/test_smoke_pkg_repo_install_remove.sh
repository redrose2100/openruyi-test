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
# @Desc      :   Smoke test: a package can be installed from the repo and removed again
# @TC        :   TC-SMOKE-PKG-11
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

EXECUTE_T=300
TEST_DIR="/tmp/smoke_pkg_repo_install_remove"
PKG="zlib"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    dnf repolist >"${TEST_DIR}/repolist.log" 2>"${TEST_DIR}/repolist.err"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    # zlib 是基础库、在仓内可确定存在；装/卸闭环一次暴露 repo 可达、GPG、依赖解析三件事。
    dnf -y install "${PKG}" >"${TEST_DIR}/install.log" 2>&1
    install_rc=$?
    rpm -q "${PKG}" >"${TEST_DIR}/after_install.log" 2>&1
    query_rc=$?
    dnf -y remove "${PKG}" >"${TEST_DIR}/remove.log" 2>&1
    remove_rc=$?
    rpm -q "${PKG}" >"${TEST_DIR}/after_remove.log" 2>&1
    query_after_rc=$?

    test "${install_rc}" -eq 0 && test "${query_rc}" -eq 0 &&
        test "${remove_rc}" -eq 0 && test "${query_after_rc}" -ne 0
    CHECK_RESULT $? 0 0 "dnf 应能从仓库装上 ${PKG} 并卸掉, 实际: install_rc=${install_rc} query_rc=${query_rc} remove_rc=${remove_rc} query_after_rc=${query_after_rc} installed='$(tr '\n' '|' <"${TEST_DIR}/after_install.log")' after_remove='$(tr '\n' '|' <"${TEST_DIR}/after_remove.log")' repolist='$(head -5 "${TEST_DIR}/repolist.log" | tr '\n' '|')' install_tail='$(tail -10 "${TEST_DIR}/install.log" | tr '\n' '|')'"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    # 用例自身失败时也要保证夹具被清掉，避免污染后续用例。
    rpm -q "${PKG}" >/dev/null 2>&1 && dnf -y remove "${PKG}" >/dev/null 2>&1
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
