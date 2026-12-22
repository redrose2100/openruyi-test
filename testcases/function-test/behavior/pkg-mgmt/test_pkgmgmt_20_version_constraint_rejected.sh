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
# @Desc      :   pkg-mgmt B04: an unsatisfiable versioned Requires is refused, dep untouched
# @TC        :   TC-FT-PKG-20
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=300
TEST_DIR="/tmp/ft_pkgmgmt_20_version_constraint_rejected"

function write_spec() {
    local name=$1 version=$2 requires=$3
    local spec="${RPM_TOPDIR}/SPECS/${name}-${version}.spec"
    {
        printf 'Name: %s\nVersion: %s\nRelease: 1\nSummary: version constraint fixture\nLicense: MIT\nBuildArch: noarch\n' "${name}" "${version}"
        [ -n "${requires}" ] && printf 'Requires: %s\n' "${requires}"
        printf '\n%%description\nVersion constraint fixture.\n\n%%install\nmkdir -p %%{buildroot}/opt/oeft/ver\n'
        printf 'printf %s > %%{buildroot}/opt/oeft/ver/%s\n\n%%files\n/opt/oeft/ver/%s\n' "'${name}-${version}\\n'" "${name}" "${name}"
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
    write_spec oeft-dep 1.0 "" || { LOG_ERROR "build dep failed: $(tail -n 8 "${RPMBUILD_LOG}" | tr '\n' ' ')"; exit 1; }
    write_spec oeft-needy 1.0 "oeft-dep >= 9.0" || { LOG_ERROR "build needy failed: $(tail -n 8 "${RPMBUILD_LOG}" | tr '\n' ' ')"; exit 1; }
    RPM_DEP=$(rpmbuild_find 'oeft-dep-1.0-1*.rpm')
    RPM_NEEDY=$(rpmbuild_find 'oeft-needy-1.0-1*.rpm')
    if [ -z "${RPM_DEP}" ] || [ -z "${RPM_NEEDY}" ]; then
        LOG_ERROR "Precondition failed: fixtures missing (dep='${RPM_DEP}' needy='${RPM_NEEDY}')"
        exit 1
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    dnf -y install "${RPM_DEP}" >"${TEST_DIR}/install_dep.log" 2>&1
    dep_rc=$?
    dnf -y install "${RPM_NEEDY}" >"${TEST_DIR}/install_needy.log" 2>&1
    needy_rc=$?
    dep_version=$(rpm -q --qf '%{VERSION}' oeft-dep 2>/dev/null)
    rpm -q oeft-needy >/dev/null 2>&1
    needy_q_rc=$?
    detail=$(grep -iE 'nothing provides|conflicting requests' "${TEST_DIR}/install_needy.log" | head -n 2 | tr '\n' '|')
    LOG_INFO "dnf version refusal evidence: ${detail:-<none>}"
    needy_state="ok"
    [ "${needy_rc}" -ne 0 ] && needy_state="refused"
    needy_rpm="absent"
    [ "${needy_q_rc}" -eq 0 ] && needy_rpm="present"

    # oeft-dep 1.0 存在但不满足 >= 9.0：必须拒装，且已装的 dep 版本不能被改动。
    assert_eq "dep_install=${dep_rc} needy_install=${needy_state} dep_version=${dep_version:-<none>} needy_package=${needy_rpm}" \
        "dep_install=0 needy_install=refused dep_version=1.0 needy_package=absent" \
        "Requires oeft-dep >= 9.0 must be rejected while only 1.0 is available"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rpm -e oeft-needy oeft-dep >/dev/null 2>&1
    rm -rf /opt/oeft/ver
    cleanup_fixture
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
