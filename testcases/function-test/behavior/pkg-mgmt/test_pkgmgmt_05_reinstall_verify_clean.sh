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
# @Desc      :   pkg-mgmt B01: dnf reinstall keeps the rpm database verifiable
# @TC        :   TC-FT-PKG-05
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=240
TEST_DIR="/tmp/ft_pkgmgmt_05_reinstall_verify_clean"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd dnf rpm
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    pick_repo_pkg unzip bc zip tree || exit 1
    LOG_INFO "package under test: ${PICK_PKG}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    dnf -y install "${PICK_PKG}" >"${TEST_DIR}/install.log" 2>&1
    install_rc=$?
    # reinstall 走同一版本的 erase+install，最容易暴露 %preun/%post 脚本残留问题。
    dnf -y reinstall "${PICK_PKG}" >"${TEST_DIR}/reinstall.log" 2>&1
    reinstall_rc=$?
    rpm -V "${PICK_PKG}" >"${TEST_DIR}/verify.out" 2>&1
    verify_rc=$?
    verify_out=$(tr '\n' '|' <"${TEST_DIR}/verify.out")

    assert_eq "install=${install_rc} reinstall=${reinstall_rc} verify_rc=${verify_rc} output=${verify_out:-<empty>}" \
        "install=0 reinstall=0 verify_rc=0 output=<empty>" \
        "dnf reinstall ${PICK_PKG} must leave a clean, verifiable rpmdb entry"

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
