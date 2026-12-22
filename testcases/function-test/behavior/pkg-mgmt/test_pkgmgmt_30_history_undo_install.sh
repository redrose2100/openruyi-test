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
# @Desc   : pkg-mgmt B06: dnf history undo reverses an install (package and file disappear)
# @TC     : TC-FT-PKG-30

source "${OET_PATH}/libs/locallibs/common_lib.sh"
source "${OET_PATH}/testcases/lib/assert.sh"
source "${OET_PATH}/testcases/lib/fixture.sh"

EXECUTE_T=300
TEST_DIR="/tmp/ft_pkgmgmt_30_history_undo_install"

function pre_test() {
    LOG_INFO "Start to prepare the test environment."
    require_root
    require_cmd dnf rpm
    rm -rf "${TEST_DIR}"
    mkdir -p "${TEST_DIR}"
    rpmbuild_tree || exit 1
    cat >"${RPM_TOPDIR}/SPECS/oeft-hist.spec" <<'SPEC'
Name:           oeft-hist
Version:        1.0
Release:        1
Summary:        history undo fixture
License:        MIT
BuildArch:      noarch

%description
History undo fixture.

%install
mkdir -p %{buildroot}/opt/oeft/hist
printf 'payload\n' > %{buildroot}/opt/oeft/hist/file

%files
/opt/oeft/hist/file
SPEC
    rpmbuild_run "${RPM_TOPDIR}/SPECS/oeft-hist.spec" || {
        LOG_ERROR "Precondition failed: cannot build oeft-hist ($(tail -n 8 "${RPMBUILD_LOG}" | tr '\n' ' '))"
        exit 1
    }
    RPM_FILE=$(rpmbuild_find 'oeft-hist-1.0-1*.rpm')
    if [ -z "${RPM_FILE}" ]; then
        LOG_ERROR "Precondition failed: oeft-hist rpm not found"
        exit 1
    fi
    LOG_INFO "End to prepare the test environment."
}

function run_test() {
    LOG_INFO "Start to run test."

    dnf -y install "${RPM_FILE}" >"${TEST_DIR}/install.log" 2>&1
    install_rc=$?
    dnf -y history undo last >"${TEST_DIR}/undo.log" 2>&1
    undo_rc=$?
    rpm -q oeft-hist >/dev/null 2>&1
    q_rc=$?
    file_state="absent"
    [ -e /opt/oeft/hist/file ] && file_state="present"

    # undo 必须同时回退 rpmdb 条目与文件，否则只是"数据库回退、磁盘残留"。
    assert_eq "install=${install_rc} undo=${undo_rc} rpm_q_rc=${q_rc} file=${file_state}" \
        "install=0 undo=0 rpm_q_rc=1 file=absent" \
        "dnf history undo of an install must remove both the package and its files"

    LOG_INFO "End to run test."
}

function post_test() {
    LOG_INFO "Start to restore the test environment."
    rpm -e oeft-hist >/dev/null 2>&1
    rm -rf /opt/oeft/hist
    cleanup_fixture
    rm -rf "${TEST_DIR}"
    LOG_INFO "End to restore the test environment."
}

main "$@"
