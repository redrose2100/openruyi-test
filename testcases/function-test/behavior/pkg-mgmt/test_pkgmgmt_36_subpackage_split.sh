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
# @Desc   : pkg-mgmt B01: subpackage payloads are split from the main package
# @TC     : TC-FT-PKG-36

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=300
TEST_DIR="/tmp/ft_pkgmgmt_36_subpackage_split"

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
Summary:        subpackage split fixture
License:        MIT
BuildArch:      noarch

%description
Main package of the subpackage split fixture.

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
        LOG_ERROR "Precondition failed: split fixtures missing (main='${RPM_MAIN}' lib='${RPM_LIB}')"
        exit 1
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    dnf -y install "${RPM_MAIN}" "${RPM_LIB}" >"${TEST_DIR}/install.log" 2>&1
    install_rc=$?
    main_files=$(rpm -ql oeft-split 2>/dev/null | tr '\n' '|')
    lib_files=$(rpm -ql oeft-split-lib 2>/dev/null | tr '\n' '|')

    # 文件必须按 %files 归到各自包：main 里不能出现 lib.so，反之亦然。
    case "${main_files}" in
    *lib.so*) split="wrong" ;;
    *) split="ok" ;;
    esac
    case "${lib_files}" in
    *lib.so*) split="${split}-lib-ok" ;;
    *) split="${split}-lib-missing" ;;
    esac

    assert_eq "install=${install_rc} split=${split} main='${main_files}' lib='${lib_files}'" \
        "install=0 split=ok-lib-ok main='/opt/oeft/split/bin/main|' lib='/opt/oeft/split/lib/lib.so|'" \
        "main/subpackage file ownership must follow the %files split"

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
