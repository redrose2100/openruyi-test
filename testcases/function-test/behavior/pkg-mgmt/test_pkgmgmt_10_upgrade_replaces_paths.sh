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
# @Desc      :   pkg-mgmt B02: upgrade removes the old path instead of keeping both versions
# @TC        :   TC-FT-PKG-10
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=300
TEST_DIR="/tmp/ft_pkgmgmt_10_upgrade_replaces_paths"

function build_pair() {
    # v1 与 v2 的文件集合故意不同：old.txt 只在 v1，new.txt 只在 v2。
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
mkdir -p %{buildroot}/opt/oeft/upg/share
printf 'old\n' > %{buildroot}/opt/oeft/upg/share/old.txt

%files
/opt/oeft/upg/share/old.txt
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
mkdir -p %{buildroot}/opt/oeft/upg/share
printf 'new\n' > %{buildroot}/opt/oeft/upg/share/new.txt

%files
/opt/oeft/upg/share/new.txt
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
        LOG_ERROR "Precondition failed: cannot build oeft-upg file-set fixtures ($(tail -n 8 "${RPMBUILD_LOG}" | tr '\n' ' '))"
        exit 1
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    dnf -y install "${RPM_V1}" >"${TEST_DIR}/install.log" 2>&1
    install_rc=$?
    old_before=0
    [ -e /opt/oeft/upg/share/old.txt ] && old_before=1

    dnf -y upgrade "${RPM_V2}" >"${TEST_DIR}/upgrade.log" 2>&1
    upgrade_rc=$?
    old_after="present"
    [ -e /opt/oeft/upg/share/old.txt ] || old_after="gone"
    new_after="missing"
    [ -e /opt/oeft/upg/share/new.txt ] && new_after="present"

    # B02：旧文件必须被替换（gone），新文件必须落盘（present），不能两个版本并存。
    assert_eq "install=${install_rc} old_before=${old_before} upgrade=${upgrade_rc} old_after=${old_after} new_after=${new_after}" \
        "install=0 old_before=1 upgrade=0 old_after=gone new_after=present" \
        "oeft-upg 1.0 -> 2.0 must remove old.txt and install new.txt (no side-by-side payload)"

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
