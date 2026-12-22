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
# @Desc      :   pkg-mgmt B02: rpm -V is clean after upgrading a package
# @TC        :   TC-FT-PKG-12
# #############################################

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=300
TEST_DIR="/tmp/ft_pkgmgmt_12_upgrade_verify_clean"

function build_pair() {
    cat >"${RPM_TOPDIR}/SPECS/oeft-upg1.spec" <<'SPEC'
Name:           oeft-upg
Version:        1.0
Release:        1
Summary:        openruyi upgrade verify fixture v1
License:        MIT
BuildArch:      noarch

%description
Upgrade verify fixture v1.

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
Summary:        openruyi upgrade verify fixture v2
License:        MIT
BuildArch:      noarch

%description
Upgrade verify fixture v2.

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
        LOG_ERROR "Precondition failed: cannot build oeft-upg verify fixtures ($(tail -n 8 "${RPMBUILD_LOG}" | tr '\n' ' '))"
        exit 1
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    dnf -y install "${RPM_V1}" >"${TEST_DIR}/install.log" 2>&1
    install_rc=$?
    dnf -y upgrade "${RPM_V2}" >"${TEST_DIR}/upgrade.log" 2>&1
    upgrade_rc=$?
    rpm -V oeft-upg >"${TEST_DIR}/verify.out" 2>&1
    verify_rc=$?
    verify_out=$(tr '\n' '|' <"${TEST_DIR}/verify.out")
    # 内容必须是 v2：若升级只是改了 rpmdb 版本号而没替换文件，这里会读回 v1。
    content=$(head -n 1 /opt/oeft/upg/bin/oeft-upg 2>/dev/null)

    assert_eq "install=${install_rc} upgrade=${upgrade_rc} verify_rc=${verify_rc} output=${verify_out:-<empty>} content=${content:-<missing>}" \
        "install=0 upgrade=0 verify_rc=0 output=<empty> content=v2" \
        "after upgrade oeft-upg files must match the v2 payload and verify clean"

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
