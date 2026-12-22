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
# @Date      :   2026-12-22
# @License   :   Mulan PSL v2
# @Desc      :   pkg-mgmt B01: rpm -V reports no deviation after a fresh install
# @TC        :   TC-FT-PKG-04
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=240
TEST_DIR="/tmp/ft_pkgmgmt_04_rpm_verify_clean"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd dnf rpm
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    pick_repo_pkg zip tree bc unzip zsh || exit 1
    LOG_INFO "package under test: ${PICK_PKG}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    dnf -y install "${PICK_PKG}" >"${TEST_DIR}/install.log" 2>&1
    install_rc=$?
    LOG_INFO "dnf install rc=${install_rc}"

    # rpm -V 同时校验大小/摘要/权限/属主/mtime；空输出才是干净状态。
    rpm -V "${PICK_PKG}" >"${TEST_DIR}/verify.out" 2>"${TEST_DIR}/verify.err"
    verify_rc=$?
    verify_out=$(tr '\n' '|' <"${TEST_DIR}/verify.out")

    # 一条断言覆盖两个必须同时成立的事实：安装成功、校验无偏差。
    assert_eq "install=${install_rc} verify_rc=${verify_rc} output=${verify_out:-<empty>}" \
        "install=0 verify_rc=0 output=<empty>" \
        "rpm -V ${PICK_PKG} must be silent (no size/mode/owner/digest deviation)"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    dnf -y remove "${PICK_PKG}" >/dev/null 2>&1
    cleanup_fixture
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
