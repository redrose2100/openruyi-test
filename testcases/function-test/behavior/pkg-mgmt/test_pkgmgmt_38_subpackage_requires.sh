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
# @Desc   : pkg-mgmt B01: main package Requires its subpackage and both resolve together
# @TC     : TC-FT-PKG-38

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=300
TEST_DIR="/tmp/ft_pkgmgmt_38_subpackage_requires"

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
Summary:        subpackage requires fixture
License:        MIT
BuildArch:      noarch
Requires:       oeft-split-lib = 1.0-1

%description
Main package Requires its own subpackage.

%package lib
Summary:        Library required by oeft-split

%description lib
Library subpackage required by the main package.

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

    # 同一事务给出两个本地 rpm：dnf 必须按 Requires 关系接受，而不是报依赖缺失。
    dnf -y install "${RPM_LIB}" "${RPM_MAIN}" >"${TEST_DIR}/install.log" 2>&1
    install_rc=$?
    requires=$(rpm -q --requires oeft-split 2>/dev/null | grep -c 'oeft-split-lib')
    main_rc=1
    rpm -q oeft-split >/dev/null 2>&1 && main_rc=0
    lib_rc=1
    rpm -q oeft-split-lib >/dev/null 2>&1 && lib_rc=0
    detail=$(grep -iE 'error|nothing provides' "${TEST_DIR}/install.log" | head -n 2 | tr '\n' '|')
    LOG_INFO "dnf evidence: ${detail:-<none>}"

    assert_eq "install=${install_rc} requires_lib=${requires} main_rc=${main_rc} lib_rc=${lib_rc}" \
        "install=0 requires_lib=1 main_rc=0 lib_rc=0" \
        "oeft-split requires oeft-split-lib = 1.0-1 and both must install in one transaction"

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
