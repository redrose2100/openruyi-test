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
# @Desc      :   pkg-mgmt B03: dnf downgrade moves VERSION 2.0 back to 1.0
# @TC        :   TC-FT-PKG-13
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=300
TEST_DIR="/tmp/ft_pkgmgmt_13_downgrade_version"

function build_pair() {
    local version content spec
    for version in 1.0 2.0; do
        content="v${version%%.*}"
        spec="${RPM_TOPDIR}/SPECS/oeft-upg-${version}.spec"
        {
            printf 'Name: oeft-upg\nVersion: %s\nRelease: 1\nSummary: downgrade fixture\n' "${version}"
            printf 'License: MIT\nBuildArch: noarch\n\n%%description\nDowngrade fixture.\n\n%%install\n'
            printf 'mkdir -p %%{buildroot}/opt/oeft/upg\nprintf %s > %%{buildroot}/opt/oeft/upg/state\n\n%%files\n/opt/oeft/upg/state\n' "'${content}\\n'"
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
        LOG_ERROR "Precondition failed: cannot build oeft-upg 1.0/2.0 ($(tail -n 8 "${RPMBUILD_LOG}" | tr '\n' ' '))"
        exit 1
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    dnf -y install "${RPM_V2}" >"${TEST_DIR}/install.log" 2>&1
    install_rc=$?
    before=$(rpm -q --qf '%{VERSION}' oeft-upg 2>/dev/null)
    dnf -y downgrade "${RPM_V1}" >"${TEST_DIR}/downgrade.log" 2>&1
    downgrade_rc=$?
    after=$(rpm -q --qf '%{VERSION}' oeft-upg 2>/dev/null)
    content=$(head -n 1 /opt/oeft/upg/state 2>/dev/null)

    assert_eq "install=${install_rc} before=${before:-<none>} downgrade=${downgrade_rc} after=${after:-<none>} content=${content:-<missing>}" \
        "install=0 before=2.0 downgrade=0 after=1.0 content=v1" \
        "dnf downgrade must migrate VERSION 2.0 -> 1.0 and replace the payload with v1"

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
