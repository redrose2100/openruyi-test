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
# @Desc      :   pkg-mgmt B03: a downgraded package can be removed without residue
# @TC        :   TC-FT-PKG-17
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=300
TEST_DIR="/tmp/ft_pkgmgmt_17_downgrade_then_remove"

function build_pair() {
    local version spec
    for version in 1.0 2.0; do
        spec="${RPM_TOPDIR}/SPECS/oeft-upg-${version}.spec"
        {
            printf 'Name: oeft-upg\nVersion: %s\nRelease: 1\nSummary: remove-after-downgrade fixture\n' "${version}"
            printf 'License: MIT\nBuildArch: noarch\n\n%%description\nRemove-after-downgrade fixture.\n\n%%install\n'
            printf 'mkdir -p %%{buildroot}/opt/oeft/upg\nprintf %s > %%{buildroot}/opt/oeft/upg/state\n\n%%files\n/opt/oeft/upg/state\n' "'${version}-payload\\n'"
        } >"${spec}"
        rpmbuild_run "${spec}" || return 1
    done
    RPM_V1=$(rpmbuild_find 'oeft-upg-1.0-1*.rpm')
    RPM_V2=$(rpmbuild_find 'oeft-upg-2.0-1*.rpm')
    [ -n "${RPM_V1}" ] && [ -n "${RPM_V2}" ]
}

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd dnf rpm
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    rpmbuild_tree || exit 1
    if ! build_pair; then
        LOG_ERROR "Precondition failed: cannot build fixtures ($(tail -n 8 "${RPMBUILD_LOG}" | tr '\n' ' '))"
        exit 1
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    dnf -y install "${RPM_V2}" >"${TEST_DIR}/install.log" 2>&1
    dnf -y downgrade "${RPM_V1}" >"${TEST_DIR}/downgrade.log" 2>&1
    downgrade_rc=$?
    dnf -y remove oeft-upg >"${TEST_DIR}/remove.log" 2>&1
    remove_rc=$?
    rpm -q oeft-upg >"${TEST_DIR}/q.out" 2>&1
    q_rc=$?
    leftover="none"
    [ -e /opt/oeft/upg/state ] && leftover="/opt/oeft/upg/state"

    assert_eq "downgrade=${downgrade_rc} remove=${remove_rc} rpm_q_rc=${q_rc} leftover=${leftover}" \
        "downgrade=0 remove=0 rpm_q_rc=1 leftover=none" \
        "removal after a downgrade must drop the rpmdb entry and the payload file"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rpm -e oeft-upg >/dev/null 2>&1
    rm -rf /opt/oeft/upg
    cleanup_fixture
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
