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
# @Date      :   2026-12-17
# @License   :   Mulan PSL v2
# @Desc      :   rpm/dnf install, remove and dependency refusal
# @TC        :   TC-TR-0014-01
# @Upstream  :   testcases/functional/package-mgmt/TC-TR-0014-01.md
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"

TEST_DIR="/tmp/oe_test_package_mgmt_basic"
TEST_PKG="htop"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    if [ -z "$(dnf -q repoquery "${TEST_PKG}" 2>/dev/null)" ]; then
        LOG_WARN "skip: ${TEST_PKG} is not available in the configured dnf repositories"
        exit 255
    fi
    if [ -z "$(rpm -q --whatrequires glibc 2>/dev/null)" ]; then
        LOG_WARN "skip: glibc is not required by any installed package, cannot verify dependency refusal"
        exit 255
    fi
    if rpm -q "${TEST_PKG}" >/dev/null 2>&1; then
        touch "${TEST_DIR}/pkg_was_installed"
        dnf -y remove "${TEST_PKG}" >"${TEST_DIR}/pre_remove.log" 2>&1
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    # Expected result 1: rpm/dnf print versions and rpm -qa lists packages.
    rpm --version >"${TEST_DIR}/rpm-version.log" 2>&1
    rpm_version_rc=$?
    dnf --version >"${TEST_DIR}/dnf-version.log" 2>&1
    dnf_version_rc=$?
    rpm -qa >"${TEST_DIR}/installed.log" 2>&1
    rpm_qa_rc=$?
    test "${rpm_version_rc}" -eq 0 && test "${dnf_version_rc}" -eq 0 && test "${rpm_qa_rc}" -eq 0 &&
        grep -q "RPM version" "${TEST_DIR}/rpm-version.log" && test -s "${TEST_DIR}/dnf-version.log" &&
        test "$(wc -l <"${TEST_DIR}/installed.log")" -gt 0
    CHECK_RESULT $? 0 0 "rpm/dnf version query failed: rpm=${rpm_version_rc} dnf=${dnf_version_rc} rpmqa=${rpm_qa_rc}"

    # Expected result 2: the original state is recorded and htop is not installed now.
    install_state_rc=0
    rpm -q "${TEST_PKG}" >"${TEST_DIR}/initial_state.log" 2>&1 || install_state_rc=$?
    test "${install_state_rc}" -ne 0 && grep -q "not installed" "${TEST_DIR}/initial_state.log"
    CHECK_RESULT $? 0 0 "${TEST_PKG} is still installed before the install step: $(cat "${TEST_DIR}/initial_state.log")"

    # Expected result 3: install succeeds, rpm -q shows name/version and deps are satisfied.
    dnf -y install "${TEST_PKG}" >"${TEST_DIR}/install.log" 2>&1
    install_rc=$?
    rpm -q "${TEST_PKG}" >"${TEST_DIR}/installed_version.log" 2>&1
    rpm_q_rc=$?
    dnf -q repoquery --requires --resolve --installed "${TEST_PKG}" >"${TEST_DIR}/requires.log" 2>&1
    requires_rc=$?
    dnf -q check --dependencies >"${TEST_DIR}/deps_check.log" 2>&1
    deps_check_rc=$?
    test "${install_rc}" -eq 0 && test "${rpm_q_rc}" -eq 0 && grep -q "^${TEST_PKG}-" "${TEST_DIR}/installed_version.log" &&
        test "${requires_rc}" -eq 0 && test -s "${TEST_DIR}/requires.log" && test "${deps_check_rc}" -eq 0
    CHECK_RESULT $? 0 0 "htop install/dependency check failed: install=${install_rc} rpmq=${rpm_q_rc} requires=${requires_rc} deps=${deps_check_rc}"

    # Expected result 4: remove succeeds and rpm -q reports the package is gone.
    dnf -y remove "${TEST_PKG}" >"${TEST_DIR}/remove.log" 2>&1
    remove_rc=$?
    rpm -q "${TEST_PKG}" >"${TEST_DIR}/after_remove.log" 2>&1
    after_remove_rc=$?
    test "${remove_rc}" -eq 0 && test "${after_remove_rc}" -eq 1
    CHECK_RESULT $? 0 0 "htop remove mismatch: remove=${remove_rc} rpmq=${after_remove_rc}"

    # Expected result 5: removing glibc is refused and glibc stays installed.
    rpm -e glibc >"${TEST_DIR}/glibc_remove.log" 2>&1
    glibc_remove_rc=$?
    rpm -q glibc >"${TEST_DIR}/glibc_state.log" 2>&1
    glibc_state_rc=$?
    test "${glibc_remove_rc}" -ne 0 && grep -q "Failed dependencies:" "${TEST_DIR}/glibc_remove.log" &&
        test "${glibc_state_rc}" -eq 0
    CHECK_RESULT $? 0 0 "glibc dependency refusal failed: rc=${glibc_remove_rc}, state_rc=${glibc_state_rc}: $(tail -n 5 "${TEST_DIR}/glibc_remove.log")"

    # Expected result 6: the original install state of htop is restored.
    restore_state_rc=0
    if [ -f "${TEST_DIR}/pkg_was_installed" ]; then
        dnf -y install "${TEST_PKG}" >"${TEST_DIR}/restore.log" 2>&1 || restore_state_rc=$?
    fi
    rpm -q "${TEST_PKG}" >"${TEST_DIR}/final_state.log" 2>&1
    final_state_rc=$?
    if [ -f "${TEST_DIR}/pkg_was_installed" ]; then
        test "${restore_state_rc}" -eq 0 && test "${final_state_rc}" -eq 0
    else
        test "${final_state_rc}" -ne 0
    fi
    CHECK_RESULT $? 0 0 "htop install state was not restored: restore=${restore_state_rc} final=${final_state_rc}"
    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    if [ -f "${TEST_DIR}/pkg_was_installed" ] && ! rpm -q "${TEST_PKG}" >/dev/null 2>&1; then
        dnf -y install "${TEST_PKG}" >/dev/null 2>&1
    fi
    rm -rf "${TEST_DIR}"
    DNF_REMOVE 1
    LOG_INFO "End to restore the test environment."
}

main "$@"
