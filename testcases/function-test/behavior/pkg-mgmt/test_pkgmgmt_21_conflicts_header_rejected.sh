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
# @Desc   : pkg-mgmt B04: Conflicts: header is honoured and the conflicting package is not installed
# @TC     : TC-FT-PKG-21

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=300
TEST_DIR="/tmp/ft_pkgmgmt_21_conflicts_header"

function write_spec() {
    local name=$1 conflicts=$2
    local spec="${RPM_TOPDIR}/SPECS/${name}.spec"
    {
        printf 'Name: %s\nVersion: 1.0\nRelease: 1\nSummary: conflicts fixture\nLicense: MIT\nBuildArch: noarch\n' "${name}"
        [ -n "${conflicts}" ] && printf 'Conflicts: %s\n' "${conflicts}"
        printf '\n%%description\nConflicts fixture.\n\n%%install\nmkdir -p %%{buildroot}/opt/oeft/conflicts\n'
        printf 'printf %s > %%{buildroot}/opt/oeft/conflicts/%s\n\n%%files\n/opt/oeft/conflicts/%s\n' "'${name}\\n'" "${name}" "${name}"
    } >"${spec}"
    rpmbuild_run "${spec}"
}

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd dnf rpm
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    rpmbuild_tree || exit 1
    write_spec oeft-a "" || { LOG_ERROR "build oeft-a failed: $(tail -n 8 "${RPMBUILD_LOG}" | tr '\n' ' ')"; exit 1; }
    write_spec oeft-b "oeft-a" || { LOG_ERROR "build oeft-b failed: $(tail -n 8 "${RPMBUILD_LOG}" | tr '\n' ' ')"; exit 1; }
    RPM_A=$(rpmbuild_find 'oeft-a-1.0-1*.rpm')
    RPM_B=$(rpmbuild_find 'oeft-b-1.0-1*.rpm')
    if [ -z "${RPM_A}" ] || [ -z "${RPM_B}" ]; then
        LOG_ERROR "Precondition failed: conflicts fixtures missing (a='${RPM_A}' b='${RPM_B}')"
        exit 1
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    dnf -y install "${RPM_A}" >"${TEST_DIR}/install_a.log" 2>&1
    a_rc=$?
    dnf -y install "${RPM_B}" >"${TEST_DIR}/install_b.log" 2>&1
    b_rc=$?
    rpm -q oeft-b >/dev/null 2>&1
    b_q_rc=$?
    rpm -q oeft-a >/dev/null 2>&1
    a_q_rc=$?
    detail=$(grep -iE 'conflicts|conflicting' "${TEST_DIR}/install_b.log" | head -n 2 | tr '\n' '|')
    LOG_INFO "dnf Conflicts evidence: ${detail:-<none>}"
    b_state="ok"
    [ "${b_rc}" -ne 0 ] && b_state="refused"
    b_pkg="absent"
    [ "${b_q_rc}" -eq 0 ] && b_pkg="present"

    assert_eq "a_install=${a_rc} b_install=${b_state} a_package_rc=${a_q_rc} b_package=${b_pkg}" \
        "a_install=0 b_install=refused a_package_rc=0 b_package=absent" \
        "oeft-b declares Conflicts: oeft-a, so dnf must refuse it while oeft-a is installed"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rpm -e oeft-b oeft-a >/dev/null 2>&1
    rm -rf /opt/oeft/conflicts
    cleanup_fixture
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
