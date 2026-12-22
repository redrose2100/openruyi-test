#!/usr/bin/bash

# Copyright (c) 2026. openRuyi contributors. ALL rights reserved.
# This program is licensed under Mulan PSL v2.
# You can use it according to the terms and conditions of the Mulan PSL v2.
#          http://license.coscl.org.cn/MulanPSL2
# THIS PROGRAM IS PROVIDED ON AN "AS IS" BASIS, WITHOUT WARRANTIES OF ANY KIND,
# EITHER EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO NON-INFRINGEMENT,
# MERCHANTABILITY OR FIT FOR A PARTICULAR PURPOSE.
# See the Mulan PSL v2 for more details.

# @Author : openruyi-autotest  @Contact : openruyi@osssc.ac.cn  @Date : 2026-12-22
# @License: Mulan PSL v2
# @Desc   : pkg-mgmt B06: dnf history undo of a repo removal reinstalls the same version
# @TC     : TC-FT-PKG-31

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=300
TEST_DIR="/tmp/ft_pkgmgmt_31_history_undo_remove"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd dnf rpm
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    # 只用仓库包：undo 一条 Remove 需要 dnf 能重新取到同一个 rpm，本地文件包取不回。
    pick_repo_pkg tree bc zip unzip zsh || exit 1
    LOG_INFO "package under test: ${PICK_PKG}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    dnf -y install "${PICK_PKG}" >"${TEST_DIR}/install.log" 2>&1
    install_rc=$?
    version_before=$(rpm -q --qf '%{VERSION}-%{RELEASE}' "${PICK_PKG}" 2>/dev/null)
    dnf -y remove "${PICK_PKG}" >"${TEST_DIR}/remove.log" 2>&1
    remove_rc=$?
    dnf -y history undo last >"${TEST_DIR}/undo.log" 2>&1
    undo_rc=$?
    version_after=$(rpm -q --qf '%{VERSION}-%{RELEASE}' "${PICK_PKG}" 2>/dev/null)
    restored="no"
    [ -n "${version_before}" ] && [ "${version_before}" = "${version_after}" ] && restored="yes"

    assert_eq "install=${install_rc} remove=${remove_rc} undo=${undo_rc} version_restored=${restored} before='${version_before:-<none>}' after='${version_after:-<none>}'" \
        "install=0 remove=0 undo=0 version_restored=yes before='${version_before:-<none>}' after='${version_before:-<none>}'" \
        "history undo of a repo remove must reinstall ${PICK_PKG} at the exact version removed"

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
