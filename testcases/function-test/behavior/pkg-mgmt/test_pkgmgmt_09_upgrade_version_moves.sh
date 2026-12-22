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
# @Desc      :   pkg-mgmt B02: upgrading 1.0 -> 2.0 migrates the installed version
# @TC        :   TC-FT-PKG-09
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=300
TEST_DIR="/tmp/ft_pkgmgmt_09_upgrade_version"

function build_pair() {
    cat >"${RPM_TOPDIR}/SPECS/oeft-upg1.spec" <<'SPEC'
Name:           oeft-upg
Version:        1.0
Release:        1
Summary:        openruyi upgrade fixture v1
License:        MIT
BuildArch:      noarch

%description
Upgrade fixture v1.

%install
mkdir -p %{buildroot}/opt/oeft/upg/bin
printf 'v1\n' > %{buildroot}/opt/oeft/upg/bin/oeft-upg

%files
/opt/oeft/upg/bin/oeft-upg
SPEC
    cat >"${RPM_TOPDIR}/SPECS/oeft-upg2.spec" <<'SPEC'
Name:           oeft-upg
Version:        2.0
Release:        1
Summary:        openruyi upgrade fixture v2
License:        MIT
BuildArch:      noarch

%description
Upgrade fixture v2.

%install
mkdir -p %{buildroot}/opt/oeft/upg/bin
printf 'v2\n' > %{buildroot}/opt/oeft/upg/bin/oeft-upg

%files
/opt/oeft/upg/bin/oeft-upg
SPEC
    rpmbuild_run "${RPM_TOPDIR}/SPECS/oeft-upg1.spec" || return 1
    rpmbuild_run "${RPM_TOPDIR}/SPECS/oeft-upg2.spec" || return 1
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
        LOG_ERROR "Precondition failed: cannot build oeft-upg 1.0/2.0 (rpmbuild log: $(tail -n 8 "${RPMBUILD_LOG}" | tr '\n' ' '))"
        exit 1
    fi
    LOG_INFO "fixtures: ${RPM_V1} ${RPM_V2}"
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    dnf -y install "${RPM_V1}" >"${TEST_DIR}/install.log" 2>&1
    install_rc=$?
    before=$(rpm -q --qf '%{VERSION}' oeft-upg 2>/dev/null)
    dnf -y upgrade "${RPM_V2}" >"${TEST_DIR}/upgrade.log" 2>&1
    upgrade_rc=$?
    after=$(rpm -q --qf '%{VERSION}' oeft-upg 2>/dev/null)

    assert_eq "install=${install_rc} before=${before:-<none>} upgrade=${upgrade_rc} after=${after:-<none>}" \
        "install=0 before=1.0 upgrade=0 after=2.0" \
        "dnf upgrade of the locally built oeft-upg rpm must migrate VERSION 1.0 -> 2.0"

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
