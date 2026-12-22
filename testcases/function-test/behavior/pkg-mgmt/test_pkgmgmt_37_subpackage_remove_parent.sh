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
# @Desc   : pkg-mgmt B01: removing a subpackage leaves its independent parent installed
# @TC     : TC-FT-PKG-37

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=300
TEST_DIR="/tmp/ft_pkgmgmt_37_subpackage_remove_parent"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd dnf rpm
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    rpmbuild_tree || exit 1
    cat >"${RPM_TOPDIR}/SPECS/oeft-split.spec" <<'SPEC'
Name:           oeft-split
Version:        1.0
Release:        1
Summary:        subpackage removal fixture
License:        MIT
BuildArch:      noarch

%description
Main package stays installed when only the subpackage is removed.

%package lib
Summary:        Library part of oeft-split

%description lib
Library subpackage of oeft-split.

%install
mkdir -p %{buildroot}/opt/oeft/split/bin %{buildroot}/opt/oeft/split/lib
printf 'main\n' > %{buildroot}/opt/oeft/split/bin/main
printf 'lib\n' > %{buildroot}/opt/oeft/split/lib/lib.so

%files
/opt/oeft/split/bin/main

%files lib
/opt/oeft/split/lib/lib.so
SPEC
    rpmbuild_run "${RPM_TOPDIR}/SPECS/oeft-split.spec" || {
        LOG_ERROR "Precondition failed: cannot build oeft-split ($(tail -n 8 "${RPMBUILD_LOG}" | tr '\n' ' '))"
        exit 1
    }
    RPM_MAIN=$(rpmbuild_find 'oeft-split-1.0-1*.rpm')
    RPM_LIB=$(rpmbuild_find 'oeft-split-lib-1.0-1*.rpm')
    if [ -z "${RPM_MAIN}" ] || [ -z "${RPM_LIB}" ]; then
        LOG_ERROR "Precondition failed: split fixtures missing"
        exit 1
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    dnf -y install "${RPM_MAIN}" "${RPM_LIB}" >"${TEST_DIR}/install.log" 2>&1
    install_rc=$?
    dnf -y remove oeft-split-lib >"${TEST_DIR}/remove.log" 2>&1
    remove_rc=$?
    main_rc=1
    rpm -q oeft-split >/dev/null 2>&1 && main_rc=0
    lib_rc=1
    rpm -q oeft-split-lib >/dev/null 2>&1 && lib_rc=0
    main_file="absent"
    [ -e /opt/oeft/split/bin/main ] && main_file="present"
    lib_file="absent"
    [ -e /opt/oeft/split/lib/lib.so ] && lib_file="present"

    assert_eq "install=${install_rc} remove=${remove_rc} main_rc=${main_rc} lib_rc=${lib_rc} main_file=${main_file} lib_file=${lib_file}" \
        "install=0 remove=0 main_rc=0 lib_rc=1 main_file=present lib_file=absent" \
        "removing oeft-split-lib must not touch oeft-split or its payload"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rpm -e oeft-split-lib oeft-split >/dev/null 2>&1
    rm -rf /opt/oeft/split
    cleanup_fixture
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
