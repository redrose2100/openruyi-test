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
# @Desc   : pkg-mgmt B06: dnf history rollback to the install transaction restores the package
# @TC     : TC-FT-PKG-32

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=300
TEST_DIR="/tmp/ft_pkgmgmt_32_history_rollback"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd dnf rpm
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    pick_repo_pkg bc tree zip unzip zsh || exit 1
    LOG_INFO "package under test: ${PICK_PKG}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    dnf -y install "${PICK_PKG}" >"${TEST_DIR}/install.log" 2>&1
    install_rc=$?
    txn_id=$(dnf history list 2>/dev/null | grep -E '^[[:space:]]*[0-9]+' | head -n 1 | awk '{print $1}')
    version_before=$(rpm -q --qf '%{VERSION}-%{RELEASE}' "${PICK_PKG}" 2>/dev/null)
    LOG_INFO "install txn id=${txn_id:-<none>} version=${version_before:-<none>}"

    if [ -z "${txn_id}" ]; then
        LOG_ERROR "Precondition failed: cannot parse a transaction id from dnf history list"
        assert_eq "txn_id=missing" "txn_id=present" "history rollback needs a transaction id"
        LOG_INFO "End to run test."
        return 0
    fi

    dnf -y remove "${PICK_PKG}" >"${TEST_DIR}/remove.log" 2>&1
    remove_rc=$?
    dnf -y history rollback "${txn_id}" >"${TEST_DIR}/rollback.log" 2>&1
    rollback_rc=$?
    version_after=$(rpm -q --qf '%{VERSION}-%{RELEASE}' "${PICK_PKG}" 2>/dev/null)
    restored="no"
    [ -n "${version_before}" ] && [ "${version_before}" = "${version_after}" ] && restored="yes"

    assert_eq "install=${install_rc} remove=${remove_rc} rollback=${rollback_rc} restored=${restored} after='${version_after:-<none>}'" \
        "install=0 remove=0 rollback=0 restored=yes after='${version_before:-<none>}'" \
        "history rollback to the install transaction must bring ${PICK_PKG} back to that version"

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
